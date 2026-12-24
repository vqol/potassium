potassium.panel(async () => {
  const quakes = await (await fetch("https://earthquake.usgs.gov/earthquakes/feed/v1.0/summary/4.5_day.geojson")).json()
  return quakes.features.sort((a, b) => b.properties.mag - a.properties.mag).slice(0, 20).map(({ properties: q }) => ({
    name: q.place,
    detail: `${Math.max(1, Math.round((Date.now() - q.time) / 36e5))} h ago`,
    value: q.mag.toFixed(1),
    tint: q.mag >= 6.5 ? "bad" : q.mag >= 5.5 ? "warn" : undefined,
    link: q.url,
  }))
})
