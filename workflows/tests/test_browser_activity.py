"""Playwright activity test: real headless Chromium against the tool service's test pages."""
import pytest
from temporalio.testing import ActivityEnvironment

from tools.agent import item_status
from workflows.activities.browser import fetch_pages


@pytest.mark.asyncio
async def test_fetch_pages_reads_status_from_page():
    items = ["item-01", "item-02", "item-20"]
    statuses = await ActivityEnvironment().run(fetch_pages, {"items": items})
    assert statuses == {i: item_status(i) for i in items}
