import early_claim
early_claim.run()
def _ota_light_boot():
    global early_claim
    try:
        from machine import RTC
        mem = RTC().memory()
    except Exception:
        return
    if not mem or len(mem) < 5 or mem[:5] != b'FBOTA':
        return
    import gc
    import sys
    sys.modules.pop('early_claim', None)
    del early_claim
    gc.collect()
    import early_ota
    early_ota.run()
_ota_light_boot()
import fb_main
fb_main.start()
