//! Camera frame pipeline on the computer: a dedicated, high-priority thread
//! takes the newest JPEG (older frames waiting in line are dropped, so
//! latency never builds up), hands it to the preview as is, and decodes it
//! only for the virtual camera, and only while an app is using it.

use std::sync::OnceLock;
use std::sync::atomic::{AtomicU64, Ordering};

use parking_lot::{Condvar, Mutex};

use crate::state::SharedRef;

struct Slot {
    frame: Mutex<Option<Vec<u8>>>,
    ready: Condvar,
}

static SLOT: OnceLock<Slot> = OnceLock::new();
/// Unix ms until which the preview is on screen.
static PREVIEW_UNTIL: AtomicU64 = AtomicU64::new(0);

fn now_ms() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}

/// Called by the UI every frame the camera preview is visible.
pub fn preview_visible() {
    PREVIEW_UNTIL.store(now_ms() + 600, Ordering::Relaxed);
}

/// Queues a JPEG frame, replacing any frame not decoded yet.
pub fn submit(jpeg: Vec<u8>) {
    if let Some(slot) = SLOT.get() {
        *slot.frame.lock() = Some(jpeg);
        slot.ready.notify_one();
    }
}

pub fn spawn(shared: SharedRef) {
    let slot = SLOT.get_or_init(|| Slot {
        frame: Mutex::new(None),
        ready: Condvar::new(),
    });
    std::thread::Builder::new()
        .name("rabt-video".into())
        .spawn(move || {
            crate::priority::configure_media_thread();
            loop {
                let jpeg = {
                    let mut f = slot.frame.lock();
                    // Sleeps until a frame arrives: no wake-ups while idle.
                    while f.is_none() {
                        slot.ready.wait(&mut f);
                    }
                    f.take().unwrap()
                };
                let preview = PREVIEW_UNTIL.load(Ordering::Relaxed) > now_ms();
                if preview {
                    // The page decodes the JPEG itself; only read the size here.
                    let size = image::ImageReader::with_format(
                        std::io::Cursor::new(&jpeg),
                        image::ImageFormat::Jpeg,
                    )
                    .into_dimensions();
                    if let Ok((w, h)) = size {
                        shared.inner.lock().put_camera_frame(
                            w as usize,
                            h as usize,
                            std::sync::Arc::new(jpeg.clone()),
                        );
                        shared.repaint();
                    }
                }
                if !crate::vcam::wants_frames() {
                    continue;
                }
                let t0 = std::time::Instant::now();
                let Ok(img) = image::load_from_memory_with_format(&jpeg, image::ImageFormat::Jpeg)
                else {
                    continue;
                };
                let rgba = img.to_rgba8();
                let t1 = std::time::Instant::now();
                crate::perf::VIDEO_DECODE.record(t1 - t0);
                let (w, h) = rgba.dimensions();
                crate::vcam::push_frame(&rgba, w, h);
                crate::perf::VIDEO_VCAM.record(t1.elapsed());
            }
        })
        .expect("spawn video thread");
}
