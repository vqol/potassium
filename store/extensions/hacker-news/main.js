const show = story => ({
  name: story.title,
  detail: `${story.num_comments ?? 0} comments`,
  value: `${story.points ?? 0}`,
  link: story.url || `https://news.ycombinator.com/item?id=${story.objectID}`,
})

potassium.panel(async () => {
  const page = await (await fetch("https://hn.algolia.com/api/v1/search?tags=front_page&hitsPerPage=20")).json()
  return page.hits.map(show)
})

potassium.search(async query => {
  const found = await (await fetch(`https://hn.algolia.com/api/v1/search?tags=story&hitsPerPage=20&query=${encodeURIComponent(query)}`)).json()
  return found.hits.map(show)
})
