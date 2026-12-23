import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
    static targets = ["name", "results", "increment"]
    static values = { items: Array }

    connect() {
        this.search()
    }

    // Save & Add Another morphs the current page, so native autofocus won't run again.
    focus() {
        this.nameTarget.focus()
        this.search()
    }

    search() {
        const query = this.nameTarget.value.trim().toLowerCase()
        this.resultsTarget.replaceChildren()
        if (!query) return

        const matches = this.itemsValue.filter(item => item.name.toLowerCase().includes(query))
        matches.sort((a, b) => Number(b.name.toLowerCase() === query) - Number(a.name.toLowerCase() === query))

        for (const item of matches.slice(0, 4)) {
            const button = document.createElement("button")
            button.type = "button"
            button.className = "btn btn-outline-secondary btn-sm"
            button.textContent = "Add one to " + item.name
            button.dataset.offlineTarget = "control"
            button.addEventListener("click", () => {
                this.incrementTarget.action = item.url
                this.incrementTarget.requestSubmit()
            })
            this.resultsTarget.append(button)
        }
    }

    added(event) {
        if (!event.detail.success) return
        this.nameTarget.value = ""
        this.focus()
    }
}
