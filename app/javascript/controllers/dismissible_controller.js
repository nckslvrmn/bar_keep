import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
    static values = { delay: Number }

    connect() {
        if (this.hasDelayValue) this.timer = setTimeout(() => this.dismiss(), this.delayValue)
    }

    disconnect() {
        clearTimeout(this.timer)
    }

    dismiss() {
        this.element.remove()
    }
}
