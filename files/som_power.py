try:
    from micropython import const
except ImportError:
    def const(x):
        return x
try:
    from settings import BMA_INT_2, BMA_LATCH, CHARGE_MA, GAUGE_I2C_ADDR, LDO_VOLTAGE, PACK_CHEM, PACK_DESIGN_MV, PACK_ENERGY_MWH, PRECHARGE_MA, TS_ENABLE, WATCHDOG_DISABLE
except ImportError:
    CHARGE_MA = const(450)
    PRECHARGE_MA = const(75)
    LDO_VOLTAGE = 3.2
    TS_ENABLE = True
    WATCHDOG_DISABLE = True
    BMA_LATCH = True
    BMA_INT_2 = 1
    GAUGE_I2C_ADDR = const(85)
    PACK_ENERGY_MWH = const(2960)
    PACK_DESIGN_MV = const(3700)
    PACK_CHEM = 'B'
def configure_som_power(charger, fuel_gauge=None, bma=None, i2c=None):
    if charger is not None:
        charger.configure_charger_control0(ts_enable=TS_ENABLE, watchdog_disable=WATCHDOG_DISABLE)
        charger.set_ldo_voltage(LDO_VOLTAGE)
        charger.set_precharge_current(PRECHARGE_MA, use_2_5mA_step=True)
        charger.set_charge_current(CHARGE_MA)
        try:
            charger.parse_flags()
        except OSError:
            pass
    if fuel_gauge is not None:
        _configure_fuel_gauge(fuel_gauge, i2c)
    if bma is not None:
        bma.set_power_mode('normal')
        bma.set_interrupt_latch(latched=BMA_LATCH)
        bma.configure_auto_wakeup(wkup_int_en=True)
        bma.map_wakeup_to_pin('INT1')
        bma.configure_interrupt_pin('INT1', open_drain=False, active_high=True)
        if BMA_INT_2 is not None:
            bma.configure_interrupt_pin('INT2', open_drain=False, active_high=True)
def _configure_fuel_gauge(fuel_gauge, i2c):
    if i2c is not None:
        try:
            found = i2c.scan() or []
        except OSError as e:
            return
        if GAUGE_I2C_ADDR not in found:
            return
    try:
        fuel_gauge.configure_pack(PACK_ENERGY_MWH, PACK_DESIGN_MV, chemistry=PACK_CHEM)
    except (OSError, RuntimeError) as e:
        pass
def enter_ship_after_pairing(charger, np_obj=None, bma=None, fuel_gauge=None):
    if np_obj is not None:
        try:
            np_obj.fill((0, 0, 0))
            np_obj.write()
        except Exception:
            pass
    try:
        from machine import Pin
        from settings import NP_DATA_PIN
        Pin(NP_DATA_PIN, Pin.OUT).value(0)
    except Exception:
        pass
    try:
        from network_helper import release_sta, stop_softap
        stop_softap()
        release_sta()
    except Exception:
        pass
    if charger is not None:
        for _ in range(5):
            try:
                if charger.disable_i2c_watchdog():
                    break
            except Exception:
                pass
        for _ in range(5):
            try:
                charger.set_ldo_enable(False)
            except Exception as e:
                pass
            try:
                if charger.ldo_is_enabled() is False:
                    break
            except Exception:
                pass
        try:
            ok = charger.enter_ship_mode()
        except Exception as e:
            pass
    if fuel_gauge is not None:
        try:
            fuel_gauge.enter_low_power()
        except Exception as e:
            pass
    if bma is not None:
        try:
            from off_check import bma_threshold
            bma.set_power_mode('low_power')
            bma.configure_wakeup_interrupt(threshold=bma_threshold(None))
            bma.configure_auto_wakeup(wkup_int_en=True)
            bma.map_wakeup_to_pin('INT1')
            bma.configure_interrupt_pin('INT1', open_drain=False, active_high=True)
        except Exception:
            pass
    if charger is not None:
        try:
            charger.release_lp()
        except Exception as e:
            pass
    try:
        from machine import deepsleep
        deepsleep()
    except Exception as e:
        pass
