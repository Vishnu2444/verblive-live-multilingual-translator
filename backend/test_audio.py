import pyaudiowpatch as pyaudio

def test_wasapi():
    p = pyaudio.PyAudio()
    try:
        wasapi_info = p.get_host_api_info_by_type(pyaudio.paWASAPI)
        default_speakers = p.get_device_info_by_index(wasapi_info["defaultOutputDevice"])
        print("Default Speakers:", default_speakers["name"])

        # Check loopback
        if not default_speakers.get("isLoopbackDevice", False):
            for loopback in p.get_loopback_device_info_generator():
                print(f"Found Loopback device: {loopback['name']} (Index {loopback['index']})")
                break
        print("WASAPI Loopback test SUCCESSFUL!")
    finally:
        p.terminate()

if __name__ == "__main__":
    test_wasapi()

