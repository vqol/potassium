// types for potassium extensions. put `/// <reference path="…/potassium.d.ts" />` at the top of main.js and your editor fills things in.

interface Row {
  /** the main text */
  name?: string
  /** smaller text next to it */
  detail?: string | number
  /** on the right, in the row's colour */
  value?: string | number
  /** 0 to 1, drawn as a little ring */
  part?: number
  /** the colour of the value */
  tint?: "good" | "warn" | "bad"
  /** an https page that opens when you press return */
  link?: string
  /** what gets copied. without it, the value or the name */
  copy?: string
}

interface Reply { ok: boolean; status: number; text(): Promise<string>; json(): Promise<any> }

interface Tools {
  /** what the person typed in settings, by key */
  settings: Record<string, string>
  /** remembered between runs, up to 64 KB of plain json */
  storage: { get(key: string): any; set(key: string, value: any): void; remove(key: string): void }
}

type Rows = Row | string | (Row | string)[]

declare const potassium: {
  /** a live card for the launcher, notch and lock screen. cards show the first 3 rows, opening it shows them all */
  panel(run: (tools: Tools) => Rows | Promise<Rows>): void
  /** runs a moment after each change in the search box. needs "search" in extension.json */
  search(run: (query: string, tools: Tools) => Rows | Promise<Rows>): void
}

/** https only, and only the "sites" in extension.json. GET or POST */
declare function fetch(url: string, options?: { method?: "GET" | "POST"; headers?: Record<string, string>; body?: string | object }): Promise<Reply>
