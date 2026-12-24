potassium.panel(async ({ settings }) => {
  const reply = await fetch(`https://api.github.com/repos/${settings.repo.trim()}`)
  if (reply.status === 404) return [{ name: "no repo with that name", detail: settings.repo }]
  if (!reply.ok) throw new Error("github said no. it allows 60 looks an hour.")
  const repo = await reply.json()
  const row = (name, count, page) => ({ name, value: count.toLocaleString("en-US"), link: repo.html_url + page })
  return [
    { ...row(repo.full_name, repo.stargazers_count, "/stargazers"), detail: "stars" },
    row("forks", repo.forks_count, "/forks"),
    row("open issues", repo.open_issues_count, "/issues"),
  ]
})
