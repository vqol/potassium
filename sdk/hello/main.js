// shown as a live card in the launcher, the notch or the lock screen
potassium.panel(async ({ settings }) => {
  const reply = await fetch(`https://api.github.com/repos/${settings.repo}`)
  if (!reply.ok) return [{ name: "no such repo", detail: settings.repo }]
  const repo = await reply.json()
  return [{ name: repo.full_name, detail: "stars", value: repo.stargazers_count.toLocaleString("en-US"), link: repo.html_url }]
})

// runs as you type, when it's open in the launcher
potassium.search(async query => {
  return [{ name: query.toUpperCase(), detail: "louder", copy: query.toUpperCase() }]
})
