function parseTimed(value) {
  if (typeof value !== "string") return []

  const source = value.slice(0, 20000)
  const offsetTag = source.match(/^\s*\[offset:\s*([+-]?\d+)\s*\]/im)
  const offset = offsetTag ? Number(offsetTag[1]) / 1000 : 0
  const timestamp = /^\[(\d{1,3}):([0-5]?\d)(?:[.:](\d{1,3}))?\]/
  const entries = []

  for (const raw of source.split(/\r?\n/)) {
    let line = raw.trim()
    const times = []
    let match
    while ((match = timestamp.exec(line)) !== null) {
      const fraction = match[3] ? Number("0." + match[3]) : 0
      times.push(Number(match[1]) * 60 + Number(match[2]) + fraction - offset)
      line = line.slice(match[0].length)
    }

    const text = line.replace(/<\d{1,3}:\d{2}(?:[.:]\d{1,3})?>/g, "").trim()
    for (const time of times) entries.push({time, text})
  }

  entries.sort((a, b) => a.time - b.time)
  return entries.some(entry => entry.text) ? entries : []
}

function activeLine(entries, position) {
  let low = 0
  let high = entries.length
  while (low < high) {
    const middle = Math.floor((low + high) / 2)
    if (entries[middle].time <= position) low = middle + 1
    else high = middle
  }
  return low - 1
}

function visibleLines(entries, active) {
  if (active < 0) {
    return entries.filter(entry => entry.text).slice(0, 3).map(entry => ({text: entry.text, active: false}))
  }
  return entries.slice(Math.max(0, active - 1), active + 2).map((entry, index) => ({
    text: entry.text,
    active: index + Math.max(0, active - 1) === active && !!entry.text
  }))
}
