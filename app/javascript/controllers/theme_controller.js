import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
    static targets = ["icon"]

    connect() {
        this.preference = window.matchMedia("(prefers-color-scheme: dark)")
        this.preference.addEventListener("change", this.followSystem)
        this.sync()
    }

    disconnect() {
        this.preference.removeEventListener("change", this.followSystem)
    }

    followSystem = ({ matches }) => {
        if (!localStorage.getItem("theme")) this.apply(matches ? "dark" : "light")
    }

    toggle() {
        const theme = document.documentElement.dataset.bsTheme === "dark" ? "light" : "dark"
        localStorage.setItem("theme", theme)
        this.apply(theme)
    }

    apply(theme) {
        document.documentElement.dataset.bsTheme = theme
        this.sync()
    }

    sync() {
        const root = document.documentElement
        this.iconTarget.textContent = root.dataset.bsTheme === "dark" ? "☀️" : "🌙"
        document.querySelector('meta[name="theme-color"]').content =
            getComputedStyle(root).getPropertyValue("--navbar-bg").trim()
    }
}
