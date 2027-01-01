import asyncio,re
from playwright.async_api import async_playwright,expect
from lovable_playwright_defaults import signed_in_context
async def main():
 async with async_playwright() as p:
  browser=await p.chromium.launch(headless=True)
  context=await signed_in_context(browser,viewport={'width':1280,'height':1800});page=await context.new_page()
  page.on('pageerror',lambda e:print('PAGEERROR:',e))
  try:
   await page.goto('http://localhost:8080/teach/units/7e76b4ae-2edb-52db-995b-51b8daa48ac1',wait_until='domcontentloaded')
   await expect(page.get_by_role('heading',name="Let's Eat! — Teacher resources",exact=True)).to_be_visible()
   await page.get_by_text('Suggested answer key',exact=True).click()
   await expect(page.get_by_text(re.compile('^# Suggested Answer Key'))).to_be_visible()
   await page.get_by_role('link',name='5. Use English',exact=True).click()
   await expect(page.get_by_role('heading',name=re.compile('^Read about Mia'))).to_be_visible()
   await expect(page.get_by_role('heading',name=re.compile('^Read about Ben'))).to_be_visible()
   section=page.locator('section').filter(has=page.get_by_role('heading',name='Activity keys & results',exact=True))
   await section.get_by_text('Unit 1 quiz — choose',exact=True).click()
   await expect(section.get_by_text('An omelet: vowel sound.',exact=False)).to_be_visible()
   await page.screenshot(path='/tmp/browser/lets-eat-teacher/teacher.png')
   print('PASS: authenticated teacher/admin resources, private keys, five lesson navigation and Mia/Ben readings.')
   await page.goto('http://localhost:8080/teach/exercise/5b491304-0cc3-5dc8-84f1-0d4ec2554fea',wait_until='domcontentloaded')
   await expect(page.get_by_role('heading',name='Unit 1 quiz — choose',exact=True)).to_be_visible()
   print('PASS: existing teacher exercise results page loads the unit quiz.')
   await page.goto('http://localhost:8080/courses/6464db55-6011-4384-acb1-deeac22968a7/units/7e76b4ae-2edb-52db-995b-51b8daa48ac1',wait_until='domcontentloaded')
   await expect(page).to_have_url(re.compile('/admin-dashboard$'))
   print('PASS: administrator is denied the learner workspace.')
  except Exception:
   print('FAILED',page.url);print(await page.locator('body').aria_snapshot());raise
  await browser.close()
asyncio.run(main())
