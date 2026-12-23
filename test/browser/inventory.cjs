// Run with Playwright against a local test server loaded with test fixtures.
const assert = require("node:assert/strict")
const { chromium } = require("playwright")

async function checkScaling(page, widths) {
    const viewport = page.viewportSize()
    const problems = []
    for (const width of widths) {
        await page.setViewportSize({ ...viewport, width })
        for (const percent of [100, 125, 150]) {
            const failures = await page.evaluate(percent => {
                const root = document.documentElement
                root.style.fontSize = percent + "%"
                const errors = []
                if (root.scrollWidth > root.clientWidth) errors.push("horizontal scrolling")

                if (innerWidth <= 480) {
                    for (const photo of document.querySelectorAll(".item-thumbnail img")) {
                        const rect = photo.getBoundingClientRect()
                        const rem = parseFloat(getComputedStyle(root).fontSize)
                        if (rect.width < 6 * rem || rect.height < 7.5 * rem) errors.push("small item photo")
                    }
                }

                const minimum = 44 * percent / 100
                for (const button of document.querySelectorAll(".quantity-controls button")) {
                    const rect = button.getBoundingClientRect()
                    if (rect.width < minimum || rect.height < minimum) errors.push("undersized quantity button")
                    const bounds = button.closest(".item-row, .item-details").getBoundingClientRect()
                    if (rect.left < bounds.left || rect.right > bounds.right) errors.push("button outside container")
                }
                for (const input of document.querySelectorAll(".quantity-input")) {
                    if (input.scrollWidth > input.clientWidth) errors.push("clipped quantity")
                }
                return errors
            }, percent)
            if (failures.length) problems.push({ width, percent, failures })
        }
    }
    await page.evaluate(() => document.documentElement.style.removeProperty("font-size"))
    await page.setViewportSize(viewport)
    assert.deepEqual(problems, [], page.url())
}

async function checkInventory(page) {
    page.setDefaultTimeout(5000)
    const errors = []
    page.on("pageerror", error => errors.push(error.message))
    page.on("response", response => {
        if (response.status() >= 400) errors.push(response.status() + " " + response.url())
    })

    await page.goto("/login")
    await page.fill("#username", "regular")
    await page.fill("#password", "password123")
    await page.getByRole("button", { name: "Sign in" }).click()
    await page.waitForSelector(".item-row")

    const filters = page.locator("#advanced-filters")
    assert.equal(await filters.isVisible(), false)
    await page.click("#filter-toggle")
    assert(await filters.isVisible())
    await page.click("#filter-toggle")

    const gin = page.locator(".item-row").filter({ hasText: "Hendricks Gin" })
    await checkScaling(page, [320, 375, 768, 1024, 1280])
    await page.context().setOffline(true)
    await page.waitForSelector(".quantity-input:disabled")
    assert(await page.locator("a[data-offline-target=control]").evaluate(el => el.inert))
    await page.context().setOffline(false)
    await page.waitForSelector(".quantity-input:enabled")

    const quantity = gin.locator(".quantity-input")
    await quantity.fill("4")
    await quantity.press("Tab")
    await page.getByText("Hendricks Gin · 4 in stock").waitFor()
    assert.equal(await page.textContent("#out-count"), "0")
    await page.getByText("Undo", { exact: true }).click()
    await page.getByText("Hendricks Gin · 0 in stock").waitFor()
    assert.equal(await quantity.inputValue(), "0")
    assert.equal(await page.textContent("#out-count"), "1")

    await page.fill("#search", "Hendricks")
    await page.waitForFunction(() => document.querySelectorAll(".item-row").length === 1)
    await page.click(".btn-outline-danger:has(#out-count)")
    await page.waitForURL(/stock_status=out_of_stock/)
    await gin.getByLabel("Add one Hendricks Gin").click()
    await page.getByText("No items match", { exact: false }).waitFor()
    assert.equal(await page.textContent("#result-count"), "0 items found")
    await page.getByText("Undo", { exact: true }).click()
    await gin.waitFor()
    assert.equal(await gin.locator("input.quantity-input").inputValue(), "0")

    await page.goto("/items/new")
    await page.fill("#item_name", "buff")
    await page.getByText("Add one to Buffalo Trace").click()
    await page.getByText("Undo", { exact: true }).click()
    await page.getByText("Buffalo Trace · 3 in stock").waitFor()
    const name = "Test bottle " + Date.now()
    await page.fill("#item_name", name)
    await page.click("summary")
    await checkScaling(page, [320, 375, 1280])
    await page.fill("#item_category_names", "Citrus")
    await page.setInputFiles("#item_image", "public/icon-512.png")
    await page.click("[name=add_another]")
    await page.getByText(name + " added.").waitFor()
    assert.equal(await page.inputValue("#item_name"), "")
    await page.waitForSelector("#item_name:focus")

    await page.setViewportSize({ width: 1280, height: 900 })
    await page.emulateMedia({ colorScheme: "dark" })
    await page.waitForSelector("html[data-bs-theme=dark]")
    await page.click(".theme-toggle")
    await page.waitForSelector("html[data-bs-theme=light]")
    await page.reload()
    await page.waitForSelector("html[data-bs-theme=light]")
    assert.equal(await page.getAttribute("meta[name=theme-color]", "content"), "#dedede")
    await page.click(".theme-toggle")
    await page.goto("/items?sort=quantity")
    await quantity.fill("8")
    await quantity.press("Tab")
    await page.getByText("Hendricks Gin · 8 in stock").waitFor()
    assert.equal(await page.locator(".item-name-cell a").last().textContent(), "Hendricks Gin")
    await page.getByText("Undo", { exact: true }).click()
    await page.getByText("Hendricks Gin · 0 in stock").waitFor()
    assert.equal(await page.locator(".item-name-cell a").first().textContent(), "Hendricks Gin")

    await page.goto("/items?search=Citrus")
    await page.getByText(name, { exact: true }).waitFor()
    await page.locator(".item-thumbnail img").evaluate(image => image.decode())
    await checkScaling(page, [320, 375, 390, 430, 480])
    assert(await filters.isVisible())
    await page.getByText("Cards", { exact: true }).click()
    await page.waitForSelector("html[data-items-view=cards]")
    await checkScaling(page, [1024, 1280])
    await page.getByText(name, { exact: true }).click()
    await page.waitForSelector("#stock-status")
    await page.locator(".quantity-input").fill("9999")
    await checkScaling(page, [320, 375, 768, 1280])
    await page.locator(".quantity-input").press("Escape")
    await page.getByLabel("Remove one " + name).click()
    await page.locator("#stock-status").getByText("Out of Stock").waitFor()
    await page.getByText("Undo", { exact: true }).click()
    await page.locator("#stock-status").getByText("In Stock").waitFor()
    page.once("dialog", dialog => dialog.accept())
    await page.getByText("Delete", { exact: true }).click()
    await page.waitForURL("**/items")
    await page.goto("/offline.html")
    await checkScaling(page, [320, 1280])
    assert.deepEqual(errors, [])
}

async function checkBackups(page) {
    await page.goto("/login")
    await page.fill("#username", "admin")
    await page.fill("#password", "password123")
    await page.getByRole("button", { name: "Sign in" }).click()
    await page.waitForSelector(".item-row")
    await page.goto("/user/edit")
    const backups = page.getByText("Backups and restore", { exact: true })
    await backups.click()
    const downloaded = page.waitForEvent("download")
    await page.getByRole("button", { name: "Create and download backup" }).click()
    const archive = await downloaded
    assert.match(archive.suggestedFilename(), /^bar-keep-.*-manual\.zip$/)

    await page.goto("/items")
    await page.getByLabel("Add one Admin Whiskey").click()
    await page.getByText("Admin Whiskey · 6 in stock").waitFor()
    await page.goto("/user/edit")
    await backups.click()
    await page.getByText("Restore from a backup", { exact: true }).click()
    await page.setInputFiles("#archive", await archive.path())
    await page.fill("#restore-password", "password123")
    await page.check("#confirm")
    await page.getByRole("button", { name: "Restore backup" }).click()
    await page.waitForURL("**/login")
    await page.fill("#username", "admin")
    await page.fill("#password", "password123")
    await page.getByRole("button", { name: "Sign in" }).click()
    await page.waitForSelector(".quantity-input")
    assert.equal(await page.inputValue(".quantity-input"), "5")
}

async function run() {
    const browser = await chromium.launch({ executablePath: process.env.CHROME_BIN })
    const page = await browser.newPage({
        baseURL: "http://127.0.0.1:4177",
        viewport: { width: 375, height: 812 },
        colorScheme: "light"
    })
    try {
        await checkInventory(page)
        await checkBackups(await browser.newPage({ baseURL: "http://127.0.0.1:4177" }))
    } finally {
        await browser.close()
    }
}

run().catch(error => { console.error(error); process.exitCode = 1 })
