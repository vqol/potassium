potassium.panel(async ({ settings }) => {
  const coins = settings.coins.toLowerCase().split(",").map(c => c.trim()).filter(Boolean).slice(0, 6)
  const reply = await fetch(`https://api.coingecko.com/api/v3/simple/price?ids=${encodeURIComponent(coins.join(","))}&vs_currencies=usd&include_24hr_change=true`)
  if (!reply.ok) throw new Error("coingecko is busy. try again in a minute.")
  const prices = await reply.json()
  return coins.filter(c => prices[c]).map(c => {
    const { usd, usd_24h_change: moved = 0 } = prices[c]
    return {
      name: c,
      detail: `${moved >= 0 ? "+" : ""}${moved.toFixed(1)}% today`,
      value: "$" + usd.toLocaleString("en-US", { maximumFractionDigits: usd < 10 ? 4 : 0 }),
      tint: moved >= 0 ? "good" : "bad",
      link: `https://www.coingecko.com/en/coins/${c}`,
    }
  })
})
