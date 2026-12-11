#![allow(non_snake_case)]

use std::ffi::c_void;
use std::ptr::null_mut;
use std::sync::atomic::{AtomicUsize, Ordering};

use parking::Mutex;
use windows::Win32::Foundation::*;
use windows::Win32::Media::KernelStreaming::*;
use windows::Win32::Media::MediaFoundation::*;
use windows::Win32::Security::Authorization::ConvertStringSecurityDescriptorToSecurityDescriptorW;
use windows::Win32::Security::{PSECURITY_DESCRIPTOR, SECURITY_ATTRIBUTES};
use windows::Win32::System::Com::StructuredStorage::PROPVARIANT;
use windows::Win32::System::Com::{IClassFactory, IClassFactory_Impl};
use windows::Win32::System::LibraryLoader::GetModuleFileNameW;
use windows::Win32::System::Memory::*;
use windows::Win32::System::Registry::*;
use windows::Win32::System::SystemServices::DLL_PROCESS_ATTACH;
use windows_core::{
    BOOL, GUID, HRESULT, IUnknown, Interface, PCWSTR, PWSTR, Ref, Result, implement,
};

use crate::shared::{self, Header};

/// std's Mutex is fine here; aliased so the code reads like the other crates.
mod parking {
    pub struct Mutex<T>(std::sync::Mutex<T>);
    impl<T> Mutex<T> {
        pub const fn new(v: T) -> Self {
            Self(std::sync::Mutex::new(v))
        }
        pub fn lock(&self) -> std::sync::MutexGuard<'_, T> {
            self.0.lock().unwrap_or_else(|e| e.into_inner())
        }
    }
}

pub const CLSID_RABT_VCAM: GUID = GUID::from_u128(shared::CLSID_U128);

static MODULE: AtomicUsize = AtomicUsize::new(0);
static OBJECTS: AtomicUsize = AtomicUsize::new(0);

fn w(s: &str) -> Vec<u16> {
    s.encode_utf16().chain(std::iter::once(0)).collect()
}

// ------------------------------------------------------------------ DLL exports

#[unsafe(no_mangle)]
extern "system" fn DllMain(module: HINSTANCE, reason: u32, _: *mut c_void) -> BOOL {
    if reason == DLL_PROCESS_ATTACH {
        MODULE.store(module.0 as usize, Ordering::Relaxed);
    }
    true.into()
}

#[unsafe(no_mangle)]
extern "system" fn DllCanUnloadNow() -> HRESULT {
    if OBJECTS.load(Ordering::SeqCst) == 0 {
        S_OK
    } else {
        S_FALSE
    }
}

#[unsafe(no_mangle)]
unsafe extern "system" fn DllGetClassObject(
    clsid: *const GUID,
    iid: *const GUID,
    out: *mut *mut c_void,
) -> HRESULT {
    unsafe {
        if out.is_null() {
            return E_POINTER;
        }
        *out = null_mut();
        if *clsid != CLSID_RABT_VCAM {
            return CLASS_E_CLASSNOTAVAILABLE;
        }
        let factory: IClassFactory = ClassFactory.into();
        factory.query(iid, out)
    }
}

/// Registers the COM class in HKLM (Frame Server only reads HKLM).
#[unsafe(no_mangle)]
extern "system" fn DllRegisterServer() -> HRESULT {
    match register(true) {
        Ok(()) => S_OK,
        Err(e) => e.code(),
    }
}

#[unsafe(no_mangle)]
extern "system" fn DllUnregisterServer() -> HRESULT {
    match register(false) {
        Ok(()) => S_OK,
        Err(e) => e.code(),
    }
}

fn module_path() -> String {
    let mut buf = [0u16; 1024];
    let n =
        unsafe { GetModuleFileNameW(Some(HMODULE(MODULE.load(Ordering::Relaxed) as _)), &mut buf) };
    String::from_utf16_lossy(&buf[..n as usize])
}

fn register(add: bool) -> Result<()> {
    let base = format!("Software\\Classes\\CLSID\\{}", shared::CLSID_STR);
    unsafe {
        if !add {
            return RegDeleteTreeW(HKEY_LOCAL_MACHINE, PCWSTR(w(&base).as_ptr())).ok();
        }
        let mut key = HKEY::default();
        let path = w(&format!("{base}\\InprocServer32"));
        RegCreateKeyExW(
            HKEY_LOCAL_MACHINE,
            PCWSTR(path.as_ptr()),
            None,
            PCWSTR::null(),
            REG_OPTION_NON_VOLATILE,
            KEY_WRITE,
            None,
            &mut key,
            None,
        )
        .ok()?;
        let set = |name: Option<&str>, value: &str| -> Result<()> {
            let v = w(value);
            let bytes = std::slice::from_raw_parts(v.as_ptr() as *const u8, v.len() * 2);
            let n = name.map(w);
            RegSetValueExW(
                key,
                n.as_ref()
                    .map(|n| PCWSTR(n.as_ptr()))
                    .unwrap_or(PCWSTR::null()),
                None,
                REG_SZ,
                Some(bytes),
            )
            .ok()
        };
        let r = set(None, &module_path()).and_then(|_| set(Some("ThreadingModel"), "Both"));
        let _ = RegCloseKey(key);
        r
    }
}

// ------------------------------------------------------------------ class factory

#[implement(IClassFactory)]
struct ClassFactory;

impl IClassFactory_Impl for ClassFactory_Impl {
    fn CreateInstance(
        &self,
        outer: Ref<IUnknown>,
        iid: *const GUID,
        out: *mut *mut c_void,
    ) -> Result<()> {
        unsafe {
            if out.is_null() {
                return Err(E_POINTER.into());
            }
            *out = null_mut();
            if outer.is_some() {
                return Err(CLASS_E_NOAGGREGATION.into());
            }
            let activator: IMFActivate = Activator::new()?.into();
            activator.query(iid, out).ok()
        }
    }

    fn LockServer(&self, _lock: BOOL) -> Result<()> {
        Ok(())
    }
}

// ------------------------------------------------------------------ attributes

/// Every object here is also an attribute store; forward to a real one.
macro_rules! delegate_attributes {
    ($t:ty) => {
        impl IMFAttributes_Impl for $t {
            fn GetItem(&self, k: *const GUID, v: *mut PROPVARIANT) -> Result<()> {
                unsafe { self.attrs.GetItem(k, Some(v)) }
            }
            fn GetItemType(&self, k: *const GUID) -> Result<MF_ATTRIBUTE_TYPE> {
                unsafe { self.attrs.GetItemType(k) }
            }
            fn CompareItem(&self, k: *const GUID, v: *const PROPVARIANT) -> Result<BOOL> {
                unsafe { self.attrs.CompareItem(k, v) }
            }
            fn Compare(
                &self,
                theirs: Ref<IMFAttributes>,
                t: MF_ATTRIBUTES_MATCH_TYPE,
            ) -> Result<BOOL> {
                unsafe { self.attrs.Compare(theirs.as_ref(), t) }
            }
            fn GetUINT32(&self, k: *const GUID) -> Result<u32> {
                unsafe { self.attrs.GetUINT32(k) }
            }
            fn GetUINT64(&self, k: *const GUID) -> Result<u64> {
                unsafe { self.attrs.GetUINT64(k) }
            }
            fn GetDouble(&self, k: *const GUID) -> Result<f64> {
                unsafe { self.attrs.GetDouble(k) }
            }
            fn GetGUID(&self, k: *const GUID) -> Result<GUID> {
                unsafe { self.attrs.GetGUID(k) }
            }
            fn GetStringLength(&self, k: *const GUID) -> Result<u32> {
                unsafe { self.attrs.GetStringLength(k) }
            }
            fn GetString(
                &self,
                k: *const GUID,
                buf: PWSTR,
                size: u32,
                len: *mut u32,
            ) -> Result<()> {
                unsafe {
                    (Interface::vtable(&self.attrs).GetString)(
                        self.attrs.as_raw(),
                        k,
                        buf,
                        size,
                        len,
                    )
                    .ok()
                }
            }
            fn GetAllocatedString(
                &self,
                k: *const GUID,
                v: *mut PWSTR,
                len: *mut u32,
            ) -> Result<()> {
                unsafe { self.attrs.GetAllocatedString(k, v, len) }
            }
            fn GetBlobSize(&self, k: *const GUID) -> Result<u32> {
                unsafe { self.attrs.GetBlobSize(k) }
            }
            fn GetBlob(
                &self,
                k: *const GUID,
                buf: *mut u8,
                size: u32,
                len: *mut u32,
            ) -> Result<()> {
                unsafe {
                    (Interface::vtable(&self.attrs).GetBlob)(self.attrs.as_raw(), k, buf, size, len)
                        .ok()
                }
            }
            fn GetAllocatedBlob(
                &self,
                k: *const GUID,
                buf: *mut *mut u8,
                size: *mut u32,
            ) -> Result<()> {
                unsafe { self.attrs.GetAllocatedBlob(k, buf, size) }
            }
            fn GetUnknown(
                &self,
                k: *const GUID,
                iid: *const GUID,
                out: *mut *mut c_void,
            ) -> Result<()> {
                unsafe {
                    (Interface::vtable(&self.attrs).GetUnknown)(self.attrs.as_raw(), k, iid, out)
                        .ok()
                }
            }
            fn SetItem(&self, k: *const GUID, v: *const PROPVARIANT) -> Result<()> {
                unsafe { self.attrs.SetItem(k, v) }
            }
            fn DeleteItem(&self, k: *const GUID) -> Result<()> {
                unsafe { self.attrs.DeleteItem(k) }
            }
            fn DeleteAllItems(&self) -> Result<()> {
                unsafe { self.attrs.DeleteAllItems() }
            }
            fn SetUINT32(&self, k: *const GUID, v: u32) -> Result<()> {
                unsafe { self.attrs.SetUINT32(k, v) }
            }
            fn SetUINT64(&self, k: *const GUID, v: u64) -> Result<()> {
                unsafe { self.attrs.SetUINT64(k, v) }
            }
            fn SetDouble(&self, k: *const GUID, v: f64) -> Result<()> {
                unsafe { self.attrs.SetDouble(k, v) }
            }
            fn SetGUID(&self, k: *const GUID, v: *const GUID) -> Result<()> {
                unsafe { self.attrs.SetGUID(k, v) }
            }
            fn SetString(&self, k: *const GUID, v: &PCWSTR) -> Result<()> {
                unsafe { self.attrs.SetString(k, *v) }
            }
            fn SetBlob(&self, k: *const GUID, buf: *const u8, size: u32) -> Result<()> {
                unsafe {
                    (Interface::vtable(&self.attrs).SetBlob)(self.attrs.as_raw(), k, buf, size).ok()
                }
            }
            fn SetUnknown(&self, k: *const GUID, v: Ref<IUnknown>) -> Result<()> {
                unsafe { self.attrs.SetUnknown(k, v.as_ref()) }
            }
            fn LockStore(&self) -> Result<()> {
                unsafe { self.attrs.LockStore() }
            }
            fn UnlockStore(&self) -> Result<()> {
                unsafe { self.attrs.UnlockStore() }
            }
            fn GetCount(&self) -> Result<u32> {
                unsafe { self.attrs.GetCount() }
            }
            fn GetItemByIndex(&self, i: u32, k: *mut GUID, v: *mut PROPVARIANT) -> Result<()> {
                unsafe { self.attrs.GetItemByIndex(i, k, Some(v)) }
            }
            fn CopyAllItems(&self, dest: Ref<IMFAttributes>) -> Result<()> {
                unsafe { self.attrs.CopyAllItems(dest.as_ref()) }
            }
        }
    };
}

fn new_attributes() -> Result<IMFAttributes> {
    let mut a = None;
    unsafe { MFCreateAttributes(&mut a, 8)? };
    a.ok_or_else(|| E_FAIL.into())
}

/// Keeps DllCanUnloadNow honest.
struct Alive;
impl Alive {
    fn new() -> Self {
        OBJECTS.fetch_add(1, Ordering::SeqCst);
        Alive
    }
}
impl Drop for Alive {
    fn drop(&mut self) {
        OBJECTS.fetch_sub(1, Ordering::SeqCst);
    }
}

// ------------------------------------------------------------------ activator

#[implement(IMFActivate)]
struct Activator {
    attrs: IMFAttributes,
    source: Mutex<Option<IMFMediaSource>>,
    _alive: Alive,
}

impl Activator {
    fn new() -> Result<Self> {
        let attrs = new_attributes()?;
        unsafe {
            attrs.SetUINT32(&MF_VIRTUALCAMERA_PROVIDE_ASSOCIATED_CAMERA_SOURCES, 1)?;
            attrs.SetGUID(&MFT_TRANSFORM_CLSID_Attribute, &CLSID_RABT_VCAM)?;
        }
        Ok(Self {
            attrs,
            source: Mutex::new(None),
            _alive: Alive::new(),
        })
    }
}

delegate_attributes!(Activator_Impl);

impl IMFActivate_Impl for Activator_Impl {
    fn ActivateObject(&self, iid: *const GUID, out: *mut *mut c_void) -> Result<()> {
        unsafe {
            if out.is_null() {
                return Err(E_POINTER.into());
            }
            *out = null_mut();
            let mut slot = self.source.lock();
            if slot.is_none() {
                *slot = Some(MediaSource::create(&self.attrs)?);
            }
            slot.as_ref().unwrap().query(iid, out).ok()
        }
    }

    fn ShutdownObject(&self) -> Result<()> {
        Ok(())
    }

    fn DetachObject(&self) -> Result<()> {
        *self.source.lock() = None;
        Ok(())
    }
}

// ------------------------------------------------------------------ media source

#[implement(
    IMFMediaSource2,
    IMFGetService,
    IMFSampleAllocatorControl,
    IKsControl,
    IMFAttributes
)]
struct MediaSource {
    attrs: IMFAttributes,
    inner: Mutex<SourceState>,
    _alive: Alive,
}

struct SourceState {
    queue: Option<IMFMediaEventQueue>,
    descriptor: Option<IMFPresentationDescriptor>,
    stream: Option<IMFMediaStream2>,
}

impl MediaSource {
    fn create(activator_attrs: &IMFAttributes) -> Result<IMFMediaSource> {
        let attrs = new_attributes()?;
        unsafe {
            activator_attrs.CopyAllItems(&attrs)?;
            // Legacy (≤30 fps) profile so apps that ask for profiles find one.
            let collection = MFCreateSensorProfileCollection()?;
            let profile = MFCreateSensorProfile(&KSCAMERAPROFILE_Legacy, 0, PCWSTR::null())?;
            profile.AddProfileFilter(0, PCWSTR(w("((RES==;FRT<=30,1;SUT==))").as_ptr()))?;
            collection.AddProfile(&profile)?;
            attrs.SetUnknown(&MF_DEVICEMFT_SENSORPROFILE_COLLECTION, &collection)?;
        }
        let source2: IMFMediaSource2 = MediaSource {
            attrs,
            inner: Mutex::new(SourceState {
                queue: None,
                descriptor: None,
                stream: None,
            }),
            _alive: Alive::new(),
        }
        .into();

        let source: IMFMediaSource = source2.cast()?;
        let stream = MediaStream::create(&source)?;
        unsafe {
            let desc = stream.GetStreamDescriptor()?;
            let pd = MFCreatePresentationDescriptor(Some(&[Some(desc)]))?;
            let queue = MFCreateEventQueue()?;
            let this = source2.as_impl();
            let mut s = this.inner.lock();
            s.queue = Some(queue);
            s.descriptor = Some(pd);
            s.stream = Some(stream);
        }
        Ok(source)
    }

    fn queue(&self) -> Result<IMFMediaEventQueue> {
        self.inner
            .lock()
            .queue
            .clone()
            .ok_or_else(|| MF_E_SHUTDOWN.into())
    }

    fn stream_impl(&self) -> Result<IMFMediaStream2> {
        self.inner
            .lock()
            .stream
            .clone()
            .ok_or_else(|| MF_E_SHUTDOWN.into())
    }
}

/// `as_impl` for an interface pointer we created ourselves.
trait AsImpl<T> {
    unsafe fn as_impl(&self) -> &T;
}
impl AsImpl<MediaSource> for IMFMediaSource2 {
    unsafe fn as_impl(&self) -> &MediaSource {
        unsafe { windows_core::AsImpl::<MediaSource>::as_impl(self) }
    }
}
impl AsImpl<MediaStream> for IMFMediaStream2 {
    unsafe fn as_impl(&self) -> &MediaStream {
        unsafe { windows_core::AsImpl::<MediaStream>::as_impl(self) }
    }
}

delegate_attributes!(MediaSource_Impl);

impl IMFMediaEventGenerator_Impl for MediaSource_Impl {
    fn GetEvent(&self, flags: MEDIA_EVENT_GENERATOR_GET_EVENT_FLAGS) -> Result<IMFMediaEvent> {
        unsafe { self.queue()?.GetEvent(flags.0) }
    }
    fn BeginGetEvent(&self, cb: Ref<IMFAsyncCallback>, state: Ref<IUnknown>) -> Result<()> {
        unsafe { self.queue()?.BeginGetEvent(cb.as_ref(), state.as_ref()) }
    }
    fn EndGetEvent(&self, result: Ref<IMFAsyncResult>) -> Result<IMFMediaEvent> {
        unsafe { self.queue()?.EndGetEvent(result.as_ref()) }
    }
    fn QueueEvent(
        &self,
        met: u32,
        ext: *const GUID,
        hr: HRESULT,
        v: *const PROPVARIANT,
    ) -> Result<()> {
        unsafe { self.queue()?.QueueEventParamVar(met, ext, hr, v) }
    }
}

impl IMFMediaSource_Impl for MediaSource_Impl {
    fn GetCharacteristics(&self) -> Result<u32> {
        Ok(MFMEDIASOURCE_IS_LIVE.0 as u32)
    }

    fn CreatePresentationDescriptor(&self) -> Result<IMFPresentationDescriptor> {
        let pd = self.inner.lock().descriptor.clone().ok_or(MF_E_SHUTDOWN)?;
        unsafe { pd.Clone() }
    }

    fn Start(
        &self,
        pd: Ref<IMFPresentationDescriptor>,
        time_format: *const GUID,
        _start: *const PROPVARIANT,
    ) -> Result<()> {
        unsafe {
            if !time_format.is_null() && *time_format != GUID::zeroed() {
                return Err(MF_E_UNSUPPORTED_TIME_FORMAT.into());
            }
            let pd = pd.ok()?;
            let (queue, ours, stream) = {
                let s = self.inner.lock();
                (
                    s.queue.clone().ok_or(MF_E_SHUTDOWN)?,
                    s.descriptor.clone().ok_or(MF_E_SHUTDOWN)?,
                    s.stream.clone().ok_or(MF_E_SHUTDOWN)?,
                )
            };
            let mut selected = BOOL::default();
            let mut desc = None;
            pd.GetStreamDescriptorByIndex(0, &mut selected, &mut desc)?;
            let desc = desc.ok_or(E_FAIL)?;
            if selected.as_bool() {
                ours.SelectStream(0)?;
                queue.QueueEventParamUnk(
                    MENewStream.0 as u32,
                    &GUID::zeroed(),
                    S_OK,
                    &stream.cast::<IUnknown>()?,
                )?;
                let ty = desc.GetMediaTypeHandler()?.GetCurrentMediaType()?;
                stream.as_impl().start(Some(&ty))?;
            } else {
                ours.DeselectStream(0)?;
                stream.as_impl().stop()?;
            }
            let time = PROPVARIANT::from(MFGetSystemTime());
            queue.QueueEventParamVar(MESourceStarted.0 as u32, &GUID::zeroed(), S_OK, &time)
        }
    }

    fn Stop(&self) -> Result<()> {
        unsafe {
            let queue = self.queue()?;
            let stream = self.stream_impl()?;
            stream.as_impl().stop()?;
            if let Some(pd) = self.inner.lock().descriptor.clone() {
                pd.DeselectStream(0)?;
            }
            let time = PROPVARIANT::from(MFGetSystemTime());
            queue.QueueEventParamVar(MESourceStopped.0 as u32, &GUID::zeroed(), S_OK, &time)
        }
    }

    fn Pause(&self) -> Result<()> {
        Err(MF_E_INVALID_STATE_TRANSITION.into())
    }

    fn Shutdown(&self) -> Result<()> {
        let mut s = self.inner.lock();
        if let Some(q) = s.queue.take() {
            let _ = unsafe { q.Shutdown() };
        }
        if let Some(st) = s.stream.take() {
            unsafe { st.as_impl().shutdown() };
        }
        s.descriptor = None;
        Ok(())
    }
}

impl IMFMediaSourceEx_Impl for MediaSource_Impl {
    fn GetSourceAttributes(&self) -> Result<IMFAttributes> {
        Ok(self.attrs.clone())
    }

    fn GetStreamAttributes(&self, id: u32) -> Result<IMFAttributes> {
        if id != 0 {
            return Err(E_FAIL.into());
        }
        self.stream_impl()?.cast()
    }

    fn SetD3DManager(&self, _manager: Ref<IUnknown>) -> Result<()> {
        // Frames are produced on the CPU; no DirectX needed.
        Ok(())
    }
}

impl IMFMediaSource2_Impl for MediaSource_Impl {
    fn SetMediaType(&self, _id: u32, _ty: Ref<IMFMediaType>) -> Result<()> {
        Ok(())
    }
}

impl IMFGetService_Impl for MediaSource_Impl {
    fn GetService(
        &self,
        _service: *const GUID,
        _iid: *const GUID,
        _out: *mut *mut c_void,
    ) -> Result<()> {
        Err(MF_E_UNSUPPORTED_SERVICE.into())
    }
}

impl IMFSampleAllocatorControl_Impl for MediaSource_Impl {
    fn SetDefaultAllocator(&self, id: u32, allocator: Ref<IUnknown>) -> Result<()> {
        if id != 0 {
            return Err(E_FAIL.into());
        }
        let alloc: IMFVideoSampleAllocatorEx = allocator.ok()?.cast()?;
        unsafe { *self.stream_impl()?.as_impl().allocator.lock() = Some(alloc) };
        Ok(())
    }

    fn GetAllocatorUsage(
        &self,
        id: u32,
        input: *mut u32,
        usage: *mut MFSampleAllocatorUsage,
    ) -> Result<()> {
        if input.is_null() || usage.is_null() {
            return Err(E_POINTER.into());
        }
        unsafe {
            *input = id;
            *usage = MFSampleAllocatorUsage_UsesProvidedAllocator;
        }
        Ok(())
    }
}

const ERROR_SET_NOT_FOUND_HR: HRESULT = HRESULT(0x80070492u32 as i32);

impl IKsControl_Impl for MediaSource_Impl {
    fn KsProperty(
        &self,
        _p: *const KSIDENTIFIER,
        _l: u32,
        _d: *mut c_void,
        _dl: u32,
        _r: *mut u32,
    ) -> Result<()> {
        Err(ERROR_SET_NOT_FOUND_HR.into())
    }
    fn KsMethod(
        &self,
        _p: *const KSIDENTIFIER,
        _l: u32,
        _d: *mut c_void,
        _dl: u32,
        _r: *mut u32,
    ) -> Result<()> {
        Err(ERROR_SET_NOT_FOUND_HR.into())
    }
    fn KsEvent(
        &self,
        _p: *const KSIDENTIFIER,
        _l: u32,
        _d: *mut c_void,
        _dl: u32,
        _r: *mut u32,
    ) -> Result<()> {
        Err(ERROR_SET_NOT_FOUND_HR.into())
    }
}

// ------------------------------------------------------------------ media stream

#[implement(IMFMediaStream2, IKsControl, IMFAttributes)]
struct MediaStream {
    attrs: IMFAttributes,
    source: Mutex<Option<IMFMediaSource>>,
    queue: Mutex<Option<IMFMediaEventQueue>>,
    descriptor: IMFStreamDescriptor,
    allocator: Mutex<Option<IMFVideoSampleAllocatorEx>>,
    state: Mutex<MF_STREAM_STATE>,
    frames: Mutex<Option<FrameReader>>,
    _alive: Alive,
}

impl MediaStream {
    fn create(source: &IMFMediaSource) -> Result<IMFMediaStream2> {
        let attrs = new_attributes()?;
        unsafe {
            attrs.SetGUID(&MF_DEVICESTREAM_STREAM_CATEGORY, &PINNAME_VIDEO_CAPTURE)?;
            attrs.SetUINT32(&MF_DEVICESTREAM_STREAM_ID, 0)?;
            attrs.SetUINT32(&MF_DEVICESTREAM_FRAMESERVER_SHARED, 1)?;
            attrs.SetUINT32(
                &MF_DEVICESTREAM_ATTRIBUTE_FRAMESOURCE_TYPES,
                MFFrameSourceTypes_Color.0 as u32,
            )?;

            let ty = MFCreateMediaType()?;
            ty.SetGUID(&MF_MT_MAJOR_TYPE, &MFMediaType_Video)?;
            ty.SetGUID(&MF_MT_SUBTYPE, &MFVideoFormat_NV12)?;
            ty.SetUINT32(&MF_MT_INTERLACE_MODE, MFVideoInterlace_Progressive.0 as u32)?;
            ty.SetUINT32(&MF_MT_ALL_SAMPLES_INDEPENDENT, 1)?;
            ty.SetUINT64(&MF_MT_FRAME_SIZE, pack(shared::WIDTH, shared::HEIGHT))?;
            ty.SetUINT32(&MF_MT_DEFAULT_STRIDE, shared::WIDTH)?;
            ty.SetUINT64(&MF_MT_FRAME_RATE, pack(shared::FPS, 1))?;
            ty.SetUINT64(&MF_MT_PIXEL_ASPECT_RATIO, pack(1, 1))?;
            ty.SetUINT32(
                &MF_MT_AVG_BITRATE,
                (shared::FRAME_BYTES as u32) * 8 * shared::FPS,
            )?;
            let descriptor = MFCreateStreamDescriptor(0, &[Some(ty.clone())])?;
            descriptor.GetMediaTypeHandler()?.SetCurrentMediaType(&ty)?;

            let stream: IMFMediaStream2 = MediaStream {
                attrs,
                source: Mutex::new(Some(source.clone())),
                queue: Mutex::new(Some(MFCreateEventQueue()?)),
                descriptor,
                allocator: Mutex::new(None),
                state: Mutex::new(MF_STREAM_STATE_STOPPED),
                frames: Mutex::new(None),
                _alive: Alive::new(),
            }
            .into();
            Ok(stream)
        }
    }

    fn queue(&self) -> Result<IMFMediaEventQueue> {
        self.queue
            .lock()
            .clone()
            .ok_or_else(|| MF_E_SHUTDOWN.into())
    }

    fn start(&self, ty: Option<&IMFMediaType>) -> Result<()> {
        let alloc = self.allocator.lock().clone().ok_or(MF_E_SHUTDOWN)?;
        let ty = match ty {
            Some(t) => t.clone(),
            None => unsafe {
                self.descriptor
                    .GetMediaTypeHandler()?
                    .GetCurrentMediaType()?
            },
        };
        unsafe {
            alloc.InitializeSampleAllocator(10, &ty)?;
            self.queue()?.QueueEventParamVar(
                MEStreamStarted.0 as u32,
                &GUID::zeroed(),
                S_OK,
                std::ptr::null(),
            )?;
        }
        let mut frames = self.frames.lock();
        if frames.is_none() {
            *frames = FrameReader::open();
        }
        *self.state.lock() = MF_STREAM_STATE_RUNNING;
        Ok(())
    }

    fn stop(&self) -> Result<()> {
        if let Some(a) = self.allocator.lock().clone() {
            unsafe { a.UninitializeSampleAllocator()? };
        }
        if let Ok(q) = self.queue() {
            unsafe {
                q.QueueEventParamVar(
                    MEStreamStopped.0 as u32,
                    &GUID::zeroed(),
                    S_OK,
                    std::ptr::null(),
                )?
            };
        }
        *self.state.lock() = MF_STREAM_STATE_STOPPED;
        Ok(())
    }

    fn shutdown(&self) {
        if let Some(q) = self.queue.lock().take() {
            let _ = unsafe { q.Shutdown() };
        }
        *self.source.lock() = None;
        *self.allocator.lock() = None;
        *self.frames.lock() = None;
    }
}

fn pack(hi: u32, lo: u32) -> u64 {
    ((hi as u64) << 32) | lo as u64
}

delegate_attributes!(MediaStream_Impl);

impl IMFMediaEventGenerator_Impl for MediaStream_Impl {
    fn GetEvent(&self, flags: MEDIA_EVENT_GENERATOR_GET_EVENT_FLAGS) -> Result<IMFMediaEvent> {
        unsafe { self.queue()?.GetEvent(flags.0) }
    }
    fn BeginGetEvent(&self, cb: Ref<IMFAsyncCallback>, state: Ref<IUnknown>) -> Result<()> {
        unsafe { self.queue()?.BeginGetEvent(cb.as_ref(), state.as_ref()) }
    }
    fn EndGetEvent(&self, result: Ref<IMFAsyncResult>) -> Result<IMFMediaEvent> {
        unsafe { self.queue()?.EndGetEvent(result.as_ref()) }
    }
    fn QueueEvent(
        &self,
        met: u32,
        ext: *const GUID,
        hr: HRESULT,
        v: *const PROPVARIANT,
    ) -> Result<()> {
        unsafe { self.queue()?.QueueEventParamVar(met, ext, hr, v) }
    }
}

impl IMFMediaStream_Impl for MediaStream_Impl {
    fn GetMediaSource(&self) -> Result<IMFMediaSource> {
        self.source
            .lock()
            .clone()
            .ok_or_else(|| MF_E_SHUTDOWN.into())
    }

    fn GetStreamDescriptor(&self) -> Result<IMFStreamDescriptor> {
        Ok(self.descriptor.clone())
    }

    fn RequestSample(&self, token: Ref<IUnknown>) -> Result<()> {
        let alloc = self.allocator.lock().clone().ok_or(MF_E_SHUTDOWN)?;
        let queue = self.queue()?;
        unsafe {
            let sample = alloc.AllocateSample()?;
            sample.SetSampleTime(MFGetSystemTime())?;
            sample.SetSampleDuration(10_000_000 / shared::FPS as i64)?;
            let buffer = sample.GetBufferByIndex(0)?;
            let buf2d: IMF2DBuffer2 = buffer.cast()?;
            let mut scanline = null_mut();
            let mut pitch = 0i32;
            let mut start = null_mut();
            let mut len = 0u32;
            buf2d.Lock2DSize(
                MF2DBuffer_LockFlags_Write,
                &mut scanline,
                &mut pitch,
                &mut start,
                &mut len,
            )?;
            {
                let mut frames = self.frames.lock();
                if frames.is_none() {
                    *frames = FrameReader::open();
                }
                write_frame(frames.as_ref(), scanline, pitch as isize);
            }
            buf2d.Unlock2D()?;
            if let Some(t) = token.as_ref() {
                sample.SetUnknown(&MFSampleExtension_Token, t)?;
            }
            queue.QueueEventParamUnk(
                MEMediaSample.0 as u32,
                &GUID::zeroed(),
                S_OK,
                &sample.cast::<IUnknown>()?,
            )
        }
    }
}

impl IMFMediaStream2_Impl for MediaStream_Impl {
    fn SetStreamState(&self, value: MF_STREAM_STATE) -> Result<()> {
        let current = *self.state.lock();
        if current == value {
            return Ok(());
        }
        match value {
            MF_STREAM_STATE_PAUSED if current == MF_STREAM_STATE_RUNNING => {
                *self.state.lock() = value;
                Ok(())
            }
            MF_STREAM_STATE_RUNNING => self.start(None),
            MF_STREAM_STATE_STOPPED => self.stop(),
            _ => Err(MF_E_INVALID_STATE_TRANSITION.into()),
        }
    }

    fn GetStreamState(&self) -> Result<MF_STREAM_STATE> {
        Ok(*self.state.lock())
    }
}

impl IKsControl_Impl for MediaStream_Impl {
    fn KsProperty(
        &self,
        _p: *const KSIDENTIFIER,
        _l: u32,
        _d: *mut c_void,
        _dl: u32,
        _r: *mut u32,
    ) -> Result<()> {
        Err(ERROR_SET_NOT_FOUND_HR.into())
    }
    fn KsMethod(
        &self,
        _p: *const KSIDENTIFIER,
        _l: u32,
        _d: *mut c_void,
        _dl: u32,
        _r: *mut u32,
    ) -> Result<()> {
        Err(ERROR_SET_NOT_FOUND_HR.into())
    }
    fn KsEvent(
        &self,
        _p: *const KSIDENTIFIER,
        _l: u32,
        _d: *mut c_void,
        _dl: u32,
        _r: *mut u32,
    ) -> Result<()> {
        Err(ERROR_SET_NOT_FOUND_HR.into())
    }
}

// ------------------------------------------------------------------ frames

/// The shared frame slot, created here (the Frame Server may create Global
/// objects; a normal desktop app may not) and opened by Rabt Desktop.
/// Frees a LocalAlloc'd security descriptor.
struct FreeOnDrop(*mut core::ffi::c_void);

impl Drop for FreeOnDrop {
    fn drop(&mut self) {
        unsafe {
            let _ = LocalFree(Some(HLOCAL(self.0)));
        }
    }
}

struct FrameReader {
    handle: HANDLE,
    view: MEMORY_MAPPED_VIEW_ADDRESS,
}

unsafe impl Send for FrameReader {}

impl FrameReader {
    fn open() -> Option<Self> {
        // SYSTEM, LocalService (Frame Server), admins and signed-in users
        // (Rabt Desktop) may read/write. No low-integrity label: sandboxed
        // low-integrity processes cannot write fake frames.
        let sddl = w("D:P(A;;GA;;;SY)(A;;GA;;;LS)(A;;GA;;;BA)(A;;GA;;;IU)");
        let mut sd = PSECURITY_DESCRIPTOR::default();
        unsafe {
            // Never fall back to default permissions.
            ConvertStringSecurityDescriptorToSecurityDescriptorW(
                PCWSTR(sddl.as_ptr()),
                1,
                &mut sd,
                None,
            )
            .ok()?;
            let _free = FreeOnDrop(sd.0);
            let sa = SECURITY_ATTRIBUTES {
                nLength: size_of::<SECURITY_ATTRIBUTES>() as u32,
                lpSecurityDescriptor: sd.0,
                bInheritHandle: false.into(),
            };
            for name in [shared::MAPPING_GLOBAL, shared::MAPPING_LOCAL] {
                let n = w(name);
                if let Ok(handle) = CreateFileMappingW(
                    INVALID_HANDLE_VALUE,
                    Some(&sa),
                    PAGE_READWRITE,
                    0,
                    shared::MAPPING_BYTES as u32,
                    PCWSTR(n.as_ptr()),
                ) {
                    let view =
                        MapViewOfFile(handle, FILE_MAP_ALL_ACCESS, 0, 0, shared::MAPPING_BYTES);
                    if view.Value.is_null() {
                        let _ = CloseHandle(handle);
                        continue;
                    }
                    let reader = FrameReader { handle, view };
                    let h = reader.header();
                    h.width.store(shared::WIDTH, Ordering::Relaxed);
                    h.height.store(shared::HEIGHT, Ordering::Relaxed);
                    h.version.store(shared::VERSION, Ordering::Relaxed);
                    h.magic.store(shared::MAGIC, Ordering::Release);
                    return Some(reader);
                }
            }
        }
        None
    }

    fn header(&self) -> &Header {
        unsafe { &*(self.view.Value as *const Header) }
    }

    fn data(&self) -> *const u8 {
        unsafe { (self.view.Value as *const u8).add(shared::HEADER_BYTES) }
    }
}

impl Drop for FrameReader {
    fn drop(&mut self) {
        unsafe {
            let _ = UnmapViewOfFile(self.view);
            let _ = CloseHandle(self.handle);
        }
    }
}

/// Copies the latest frame into the sample, or paints a placeholder when no
/// phone is streaming.
unsafe fn write_frame(frames: Option<&FrameReader>, dst: *mut u8, pitch: isize) {
    let (wd, ht) = (shared::WIDTH as usize, shared::HEIGHT as usize);
    let now = shared::now_ms();
    let fresh = frames.and_then(|f| {
        let h = f.header();
        h.consumer_ms.store(now, Ordering::Relaxed);
        let last = h.frame_ms.load(Ordering::Acquire);
        (last > 0 && now.saturating_sub(last) < 2_000).then_some(f)
    });
    unsafe {
        match fresh {
            Some(f) => {
                // Seqlock read: retry if the desktop wrote during our copy
                // (its write is a single ~1 ms memcpy).
                let seq = &f.header().seq;
                for _ in 0..8 {
                    let before = seq.load(Ordering::Acquire);
                    if before % 2 == 1 {
                        std::thread::sleep(std::time::Duration::from_micros(300));
                        continue;
                    }
                    copy_frame(f.data(), dst, pitch, wd, ht);
                    std::sync::atomic::fence(Ordering::Acquire);
                    if seq.load(Ordering::Relaxed) == before {
                        break;
                    }
                }
            }
            None => paint_placeholder(dst, pitch, wd, ht),
        }
    }
}

unsafe fn copy_frame(src: *const u8, dst: *mut u8, pitch: isize, wd: usize, ht: usize) {
    unsafe {
        for y in 0..ht {
            std::ptr::copy_nonoverlapping(src.add(y * wd), dst.offset(y as isize * pitch), wd);
        }
        let uv_src = src.add(wd * ht);
        let uv_dst = dst.offset(pitch * ht as isize);
        for y in 0..ht / 2 {
            std::ptr::copy_nonoverlapping(
                uv_src.add(y * wd),
                uv_dst.offset(y as isize * pitch),
                wd,
            );
        }
    }
}

/// Dark background with a soft green bar: "Rabt camera, waiting for phone".
unsafe fn paint_placeholder(dst: *mut u8, pitch: isize, wd: usize, ht: usize) {
    unsafe {
        for y in 0..ht {
            let row = dst.offset(y as isize * pitch);
            std::ptr::write_bytes(row, 28, wd);
            // Thin accent line across the middle.
            if (ht / 2 - 2..ht / 2 + 2).contains(&y) {
                std::ptr::write_bytes(row.add(wd * 2 / 5), 120, wd / 5);
            }
        }
        let uv = dst.offset(pitch * ht as isize);
        for y in 0..ht / 2 {
            let row = uv.offset(y as isize * pitch);
            std::ptr::write_bytes(row, 128, wd);
            if (ht / 4 - 1..ht / 4 + 1).contains(&y) {
                for x in (wd * 2 / 5..wd * 3 / 5).step_by(2) {
                    *row.add(x) = 100; // U
                    *row.add(x + 1) = 90; // V → green tint
                }
            }
        }
    }
}
