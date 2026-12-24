potassium.search(async query => {
  const found = await (await fetch(`https://registry.npmjs.org/-/v1/search?size=20&text=${encodeURIComponent(query)}`)).json()
  return found.objects.map(({ package: p }) => ({
    name: p.name,
    detail: p.description || "",
    value: p.version,
    copy: `npm install ${p.name}`,
  }))
})
