//! One foreground operation per connection. No discovery or unsolicited connections.
use std::{net::Ipv4Addr, panic::catch_unwind, slice};
use zectrix_sdk::{Device, Error, ImageFormat, OpenOptions};

fn result_code(error: Error) -> i32 {
    match error {
        Error::Busy => 2,
        Error::NoDevice => 3,
        Error::InvalidOptions(_) => 4,
        Error::ResultUnknown | Error::Disconnected => 5,
        Error::DeviceFailure => 6,
        Error::InvalidImage(_) => 7,
        _ => 8,
    }
}

/// Send a continuous-tone PNG. The vendor SDK negotiates the active palette
/// and waits for the device's display acknowledgement. Never retry a new image.
///
/// # Safety
/// `png` must point to `length` readable bytes throughout the call.
#[no_mangle]
pub unsafe extern "C" fn tinta_note4_show(
    ipv4: u32,
    port: u16,
    bits: u8,
    png: *const u8,
    length: usize,
) -> i32 {
    let ip = Ipv4Addr::from(ipv4);
    if !(ip.is_private() || ip.is_loopback())
        || port == 0
        || png.is_null()
        || !(8..=8 * 1024 * 1024).contains(&length)
    {
        return 1;
    }
    let format = match bits {
        1 => ImageFormat::Mono,
        4 => ImageFormat::Gray16,
        _ => return 1,
    };
    let bytes = unsafe { slice::from_raw_parts(png, length) };
    if !bytes.starts_with(b"\x89PNG\r\n\x1a\n") {
        return 7;
    }
    catch_unwind(|| {
        let Ok(rt) = tokio::runtime::Builder::new_current_thread()
            .enable_all()
            .build()
        else {
            return 8;
        };
        rt.block_on(async {
            let device = match Device::open(OpenOptions {
                target: Some(format!("{ip}:{port}")),
                client_name: Some("Tinta Studio".into()),
            })
            .await
            {
                Ok(device) => device,
                Err(e) => return result_code(e),
            };
            let result = device.show_with_format(bytes, format).await;
            let _ = device.close().await;
            result.map_or_else(result_code, |()| 0)
        })
    })
    .unwrap_or(8)
}
