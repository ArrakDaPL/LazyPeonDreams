local _, addon = ...

function addon.formatNumber(value, ordinaryFormat)
    if math.abs(value) >= 1e9 then
        local scientific = string.format("%.3e", value)
        return (scientific:gsub("e%+0*", "e"))
    end
    return string.format(ordinaryFormat, value)
end

function addon.formatDuration(seconds)
    if seconds >= 1e9 then
        return addon.formatNumber(seconds, "%.0f") .. "s"
    end
    seconds = math.floor(seconds)
    return string.format("%dh %02dm %02ds", math.floor(seconds / 3600),
        math.floor(seconds / 60) % 60, seconds % 60)
end
