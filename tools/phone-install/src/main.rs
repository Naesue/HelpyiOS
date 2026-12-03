//! Signs and installs an IPA on a phone plugged in by USB with what iloader
//! already keeps in the "iloader" keyring service: its one saved Apple ID,
//! its certificate and its anisette identity. Every setting copies iloader
//! 2.4.3 (`src-tauri/src/account.rs`): another machine name would make Apple
//! issue a second certificate, and another anisette identity would ask for a
//! 2FA code on every run.

use std::{env, fs, io::IsTerminal, path::PathBuf};

use idevice::{
    provider::UsbmuxdProvider,
    usbmuxd::{Connection, UsbmuxdAddr, UsbmuxdConnection},
};
use isideload::{
    anisette::{AnisetteClientInfo, remote_v3::RemoteV3AnisetteProvider},
    auth::apple_account::{AppleAccount, TwoFactorCallbackParams, TwoFactorCallbackResponse},
    dev::developer_session::DeveloperSession,
    sideload::{
        SideloaderBuilder,
        builder::{ExtensionsBehavior, ExtensionsBehaviorSelection, MaxCertsBehavior},
    },
    util::{
        callbacks::{ExtensionsBehaviorCallbackBox, MaxCertsCallbackBox},
        keyring_storage::KeyringStorage,
    },
};
use keyring::Entry;
use rootcause::prelude::*;

const KEYRING_SERVICE: &str = "iloader";
const MACHINE_NAME: &str = "iloader";
const ILOADER_DATA_DIR: &str = "me.nabdev.iloader";
const ANISETTE_URL: &str = "https://mac-ani.jkcoxson.com";
const CLIENT_INFO: &str =
    "<MacBookPro17,1> <Mac OS X;27.2.1;26B131> <com.apple.AuthKit/1 (com.apple.akd/1.0)>";
const USER_AGENT: &str = "akd/1.0 CFNetwork/3896.200.61 Darwin/27.2.0";

#[tokio::main]
async fn main() {
    if let Err(error) = run().await {
        eprintln!("phone-install: {error:?}");
        std::process::exit(1);
    }
}

async fn run() -> Result<(), Report> {
    install_crypto_provider()?;
    isideload::init()?;
    let (ipa, udid) = arguments()?;
    let email = saved_apple_id()?;
    install(log_in(&email).await?, &email, ipa, &udid).await
}

fn install_crypto_provider() -> Result<(), Report> {
    if rustls::crypto::ring::default_provider().install_default().is_err() {
        bail!("Failed to install rustls' ring crypto provider");
    }
    Ok(())
}

fn arguments() -> Result<(PathBuf, String), Report> {
    let mut args = env::args().skip(1);
    match (args.next(), args.next(), args.next()) {
        (Some(ipa), Some(udid), None) => Ok((PathBuf::from(ipa), udid)),
        _ => bail!("usage: phone-install <ipa> <udid>"),
    }
}

/// The tool signs with the one Apple ID iloader saved and never picks among several.
fn saved_apple_id() -> Result<String, Report> {
    let path = data_home()?.join(ILOADER_DATA_DIR).join("data.json");
    let shown = path.display();
    let text = fs::read_to_string(&path).context("Failed to read iloader's saved Apple IDs")?;
    let saved: serde_json::Value =
        serde_json::from_str(&text).context("iloader's data.json is not JSON")?;
    match saved["ids"].as_array().map(Vec::as_slice) {
        Some([serde_json::Value::String(email)]) => Ok(email.clone()),
        _ => bail!("{shown} must hold exactly one Apple ID: log in once in iloader"),
    }
}

fn data_home() -> Result<PathBuf, Report> {
    if let Some(data_home) = env::var_os("XDG_DATA_HOME") {
        return Ok(PathBuf::from(data_home));
    }
    match env::var_os("HOME") {
        Some(home) => Ok(PathBuf::from(home).join(".local/share")),
        None => bail!("Neither XDG_DATA_HOME nor HOME is set"),
    }
}

async fn log_in(email: &str) -> Result<AppleAccount, Report> {
    let password = Entry::new(KEYRING_SERVICE, email)
        .context("Failed to open iloader's keyring entry")?
        .get_password()
        .context("Failed to read the Apple ID password iloader saved")?;
    let account = AppleAccount::builder(&email.to_lowercase())
        .anisette_provider(anisette()?)
        .login(&password, two_factor_code)
        .await?;
    Ok(account)
}

fn anisette() -> Result<RemoteV3AnisetteProvider, Report> {
    Ok(RemoteV3AnisetteProvider::default()?
        .set_serial_number("0".to_string())
        .set_storage(Box::new(KeyringStorage::new(KEYRING_SERVICE.to_string())))
        .set_client_info_override(Some(AnisetteClientInfo {
            client_info: CLIENT_INFO.to_string(),
            user_agent: USER_AGENT.to_string(),
        }))
        .set_url(ANISETTE_URL))
}

/// Reusing iloader's anisette identity normally spares the code; when Apple
/// still asks, only someone at a terminal can type it.
async fn two_factor_code(
    params: TwoFactorCallbackParams,
) -> Result<TwoFactorCallbackResponse, Report> {
    if !std::io::stdin().is_terminal() {
        bail!("Apple asks for a 2FA code: run the install again in a terminal to type it");
    }
    if let Some(refusal) = params.last_error {
        eprintln!("Apple refused the last code: {refusal}");
    }
    eprintln!("Type the 2FA code Apple just sent:");
    let mut code = String::new();
    std::io::stdin().read_line(&mut code).context("Failed to read the 2FA code")?;
    Ok(TwoFactorCallbackResponse::SubmitCode(code.trim().to_string()))
}

async fn install(
    mut account: AppleAccount,
    email: &str,
    ipa: PathBuf,
    udid: &str,
) -> Result<(), Report> {
    let session = DeveloperSession::from_account(&mut account).await?;
    let mut sideloader =
        SideloaderBuilder::<MaxCertsCallbackBox, ExtensionsBehaviorCallbackBox>::new(
            session,
            email.to_lowercase(),
        )
        .machine_name(MACHINE_NAME.to_string())
        .storage(Box::new(KeyringStorage::new(KEYRING_SERVICE.to_string())))
        .extensions_behavior(ExtensionsBehaviorSelection::Fixed(ExtensionsBehavior::ReuseMain))
        // At the certificate limit, fail instead of revoking one iloader may still use.
        .max_certs_behavior(MaxCertsBehavior::Error)
        .build();
    let phone = plugged_phone(udid).await?;
    sideloader
        .install_app(&phone, ipa, true, None::<fn(f32) -> std::future::Ready<()>>, None)
        .await?;
    eprintln!("Installed on {udid}");
    Ok(())
}

async fn plugged_phone(udid: &str) -> Result<UsbmuxdProvider, Report> {
    let mut usbmuxd = UsbmuxdConnection::default().await.context("Failed to reach usbmuxd")?;
    let devices = usbmuxd.get_devices().await.context("Failed to list usbmuxd's phones")?;
    let address = UsbmuxdAddr::from_env_var().context("Invalid usbmuxd address")?;
    let is_plugged = |connection: &Connection| matches!(connection, Connection::Usb);
    match devices.iter().find(|device| device.udid == udid && is_plugged(&device.connection_type)) {
        Some(device) => Ok(device.to_provider(address, MACHINE_NAME)),
        None => bail!("No phone {udid} plugged in by USB"),
    }
}
