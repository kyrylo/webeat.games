import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "select", "button", "list", "flag", "label" ]

  connect() {
    this.element.classList.add("is-enhanced")
    this.sync()
    this.close()
    this.outsideClick = this.closeOnOutsideClick.bind(this)
    document.addEventListener("click", this.outsideClick)
  }

  disconnect() {
    document.removeEventListener("click", this.outsideClick)
  }

  toggle(event) {
    event.preventDefault()
    this.isOpen ? this.close() : this.open()
  }

  open() {
    this.isOpen = true
    this.listTarget.hidden = false
    this.buttonTarget.setAttribute("aria-expanded", "true")
    const selected = this.selectedOption()
    selected?.focus()
    selected?.scrollIntoView({ block: "nearest" })
  }

  close() {
    this.isOpen = false
    this.listTarget.hidden = true
    this.buttonTarget.setAttribute("aria-expanded", "false")
  }

  choose(event) {
    event.preventDefault()
    this.selectTarget.value = event.currentTarget.dataset.value
    this.selectTarget.dispatchEvent(new Event("change", { bubbles: true }))
    this.sync()
    this.close()
    this.buttonTarget.focus()
  }

  sync() {
    const option = this.selectTarget.selectedOptions[0]
    const name = option?.value ? option.textContent.trim() : "Not specified"
    this.labelTarget.textContent = name
    const flag = option?.dataset.flag
    if (flag) {
      this.flagTarget.src = flag
      this.flagTarget.hidden = false
    } else {
      this.flagTarget.hidden = true
      this.flagTarget.removeAttribute("src")
    }
    this.optionElements().forEach((item) => {
      item.setAttribute("aria-selected", item.dataset.value === this.selectTarget.value ? "true" : "false")
    })
  }

  buttonKey(event) {
    if (event.key === "ArrowDown" || event.key === "Enter" || event.key === " ") {
      event.preventDefault()
      this.open()
    } else if (event.key === "Escape") {
      this.close()
    }
  }

  listKey(event) {
    const options = this.optionElements()
    const index = options.indexOf(document.activeElement)
    if (event.key === "Escape") {
      event.preventDefault()
      this.close()
      this.buttonTarget.focus()
    } else if (event.key === "ArrowDown") {
      event.preventDefault()
      options[Math.min(index + 1, options.length - 1)]?.focus()
    } else if (event.key === "ArrowUp") {
      event.preventDefault()
      options[Math.max(index - 1, 0)]?.focus()
    } else if (event.key === "Home") {
      event.preventDefault()
      options[0]?.focus()
    } else if (event.key === "End") {
      event.preventDefault()
      options[options.length - 1]?.focus()
    } else if (event.key === "Enter" || event.key === " ") {
      event.preventDefault()
      document.activeElement?.click()
    }
  }

  closeOnOutsideClick(event) {
    if (this.isOpen && !this.element.contains(event.target)) this.close()
  }

  optionElements() {
    return Array.from(this.listTarget.querySelectorAll("[role=option]"))
  }

  selectedOption() {
    return this.optionElements().find((item) => item.dataset.value === this.selectTarget.value) || this.optionElements()[0]
  }
}
