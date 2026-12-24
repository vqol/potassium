potassium.panel(async ({ settings }) => {
  const reply = await fetch(`https://date.nager.at/api/v3/NextPublicHolidays/${encodeURIComponent(settings.country.trim().toUpperCase())}`)
  if (!reply.ok) return [{ name: "use a two letter country, like CH or US" }]
  const today = new Date(new Date().toDateString())
  return (await reply.json()).slice(0, 12).map(day => {
    const [y, m, d] = day.date.split("-").map(Number)
    const left = Math.round((new Date(y, m - 1, d) - today) / 864e5)
    return { name: day.name, detail: day.localName === day.name ? "" : day.localName, value: left === 0 ? "today" : left === 1 ? "tomorrow" : `${left} days` }
  })
})
