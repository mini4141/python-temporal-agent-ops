"""The one browser activity: Playwright (headless Chromium) opens each item's page and reads its status."""
from playwright.async_api import async_playwright
from temporalio import activity

from . import TOOLS_URL, demo_delay, record


@activity.defn(name="fetch_pages")
async def fetch_pages(inp: dict) -> dict:
    await demo_delay()
    statuses = {}
    async with async_playwright() as p:
        browser = await p.chromium.launch()
        page = await browser.new_page()
        for item in inp["items"]:
            activity.heartbeat(item)
            await page.goto(f"{TOOLS_URL}/page/{item}")
            statuses[item] = await page.locator("#status").inner_text()
        await browser.close()
    if inp.get("task_id"):
        await record(inp["task_id"], "fetch", {"pages": len(statuses), "statuses": statuses})
    return statuses
