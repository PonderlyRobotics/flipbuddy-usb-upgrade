ALLOWED_CHECK_S = (300, 1800, 7200)
BMA_USUAL_THRESHOLD = 4
MPU_USUAL_THRESHOLD = 2
MPU_USUAL_DIV = 16
def coerce_check_s(raw, upload_s, default_s=300):
    if type(raw) is int and raw in ALLOWED_CHECK_S:
        return raw
    try:
        upload = int(upload_s)
    except (TypeError, ValueError):
        return default_s
    if upload <= 0:
        return default_s
    return upload
def sleep_seconds(interval_s, elapsed_s, motion):
    interval = interval_s if interval_s and interval_s > 0 else 300
    if not motion or elapsed_s is None:
        return interval
    remain = int(interval - elapsed_s)
    if remain > 1:
        return remain
    return 1
def bma_threshold(_level):
    return BMA_USUAL_THRESHOLD
_MPU_MOTION = (MPU_USUAL_THRESHOLD, MPU_USUAL_DIV)
def mpu_motion(_level):
    return _MPU_MOTION
