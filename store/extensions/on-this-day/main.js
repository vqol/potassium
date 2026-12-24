potassium.panel(async () => {
  const now = new Date(), two = n => String(n).padStart(2, "0")
  const page = await (await fetch(`https://en.wikipedia.org/api/rest_v1/feed/onthisday/selected/${two(now.getMonth() + 1)}/${two(now.getDate())}`)).json()
  // oldest first
  return page.selected.sort((a, b) => a.year - b.year).slice(0, 20).map(e => ({ name: e.text, value: String(e.year), link: e.pages[0]?.content_urls?.desktop?.page }))
})
