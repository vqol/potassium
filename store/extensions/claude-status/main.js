const words = { operational: "up", degraded_performance: "slow", partial_outage: "partly down", major_outage: "down", under_maintenance: "maintenance" }

potassium.panel(async () => {
  const page = await (await fetch("https://status.claude.com/api/v2/summary.json")).json()
  const parts = page.components.filter(c => !c.group && !c.only_show_if_degraded)
  // anything broken goes first
  parts.sort((a, b) => (a.status === "operational") - (b.status === "operational"))
  return parts.map(c => ({
    name: c.name,
    value: words[c.status] ?? c.status,
    tint: c.status === "operational" ? "good" : c.status === "major_outage" ? "bad" : "warn",
    link: "https://status.claude.com",
  }))
})
