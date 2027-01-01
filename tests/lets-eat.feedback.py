import asyncio,re
from playwright.async_api import async_playwright,expect
from lovable_playwright_defaults import signed_in_context
async def main():
 async with async_playwright() as p:
  browser=await p.chromium.launch(headless=True);context=await signed_in_context(browser,viewport={'width':1280,'height':1800});page=await context.new_page()
  try:
   await page.goto('http://localhost:8080/teach/units/7e76b4ae-2edb-52db-995b-51b8daa48ac1',wait_until='domcontentloaded')
   section=page.locator('section').filter(has=page.get_by_role('heading',name='Writing for teacher review',exact=True))
   entry=section.locator('div.rounded-xl').filter(has_text='Verification fixture: I want a smoothie. I need some milk.')
   await expect(entry).to_be_visible()
   await entry.get_by_role('textbox',name=re.compile('^Teacher feedback')).fill('Well done! Clear use of want and need.')
   await entry.get_by_role('button',name='Save feedback',exact=True).click()
   await expect(page.get_by_text('Feedback saved.',exact=True)).to_be_visible()
   await page.reload(wait_until='domcontentloaded')
   await expect(page.get_by_role('textbox',name=re.compile('^Teacher feedback'))).to_have_value('Well done! Clear use of want and need.')
   print('PASS: staff writing feedback saves and persists after reload on a temporary fixture.')
  except Exception:
   print('FAILED',page.url);print(await page.locator('body').aria_snapshot());raise
  await browser.close()
asyncio.run(main())
