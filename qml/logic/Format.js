.pragma library

//? Numbers as people read them. Bytes are 1024-based with IEC units. Values
//? and units stay apart where a column aligns them.

const byteUnits = ["B", "KiB", "MiB", "GiB", "TiB", "PiB"]

//? One decimal while it says something, from `firstDecimalUnit` upwards
function scaled(bytes, firstDecimalUnit, fixedUnit) {
    let value = Math.max(0, Number(bytes) || 0)
    let unit = 0
    const digits = () => unit >= firstDecimalUnit && value < 99.95 ? 1 : 0
    while (unit < byteUnits.length - 1
            && (fixedUnit !== undefined ? unit < fixedUnit : Number(value.toFixed(digits())) >= 1024)) {
        value /= 1024
        ++unit
    }
    return { value: value.toFixed(digits()), unit: byteUnits[unit], index: unit }
}

//? {value, unit} of an amount: MiB in whole numbers, GiB with a decimal
function bytes(amount) {
    const parts = scaled(amount, 3)
    return { value: parts.value, unit: parts.unit }
}

//? {value, unit} of a rate in bytes per second, with a decimal from MiB/s
function rate(bytesPerSecond) {
    const parts = scaled(bytesPerSecond, 2)
    return { value: parts.value, unit: parts.unit + "/s" }
}

//? {value, unit} of "used / total", both in the unit of the total
function usage(used, total) {
    const whole = scaled(total, 3)
    return { value: scaled(used, 3, whole.index).value + " / " + whole.value, unit: whole.unit }
}

function joined(parts) {
    if (parts.unit === "" || parts.unit === undefined)
        return String(parts.value)
    return parts.value + (parts.unit === "%" ? "" : " ") + parts.unit
}

function fraction(part, whole) {
    return whole > 0 ? Math.min(Math.max(part / whole, 0), 1) : 0
}

//? With the group separators of the user's locale
function count(amount) {
    return (Number(amount) || 0).toLocaleString(Qt.locale(), "f", 0)
}

//? The two largest units: "3d 4h", "4h 12m" or "12m"
function duration(seconds) {
    const whole = Math.max(0, Math.floor(seconds))
    const days = Math.floor(whole / 86400)
    const hours = Math.floor((whole % 86400) / 3600)
    const minutes = Math.floor((whole % 3600) / 60)
    if (days > 0)
        return days + "d " + hours + "h"
    if (hours > 0)
        return hours + "h " + minutes + "m"
    return minutes + "m"
}

//? {value, unit} of a text such as "3.1 GHz"
function splitUnit(text) {
    const at = text.indexOf(" ")
    return at < 0 ? { value: text, unit: "" } : { value: text.slice(0, at), unit: text.slice(at + 1) }
}
