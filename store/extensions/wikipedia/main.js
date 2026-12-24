potassium.search(async query => {
  const found = await (await fetch(`https://en.wikipedia.org/w/rest.php/v1/search/page?limit=15&q=${encodeURIComponent(query)}`)).json()
  return found.pages.map(p => ({ name: p.title, detail: p.description || "", link: `https://en.wikipedia.org/wiki/${encodeURIComponent(p.key)}` }))
})
