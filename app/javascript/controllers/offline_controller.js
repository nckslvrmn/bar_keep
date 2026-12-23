import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
    static targets = ["banner", "control"]

    connect() {
        this.update()
    }

    update() {
        for (const banner of this.bannerTargets) banner.classList.toggle("d-none", navigator.onLine)
        for (const control of this.controlTargets) this.updateControl(control)
    }

    // Turbo can insert controls after the page went offline.
    controlTargetConnected(control) {
        this.updateControl(control)
    }

    updateControl(control) {
        const offline = !navigator.onLine
        if (control instanceof HTMLAnchorElement) control.inert = offline
        else control.disabled = offline

        control.classList.toggle("opacity-50", offline)
        control.title = offline ? "Unavailable offline" : ""
    }
}
