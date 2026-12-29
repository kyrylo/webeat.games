import { Controller } from "@hotwired/stimulus"

const NOT_SPECIFIED = "Not specified"

export default class extends Controller {
  static targets = [ "select", "input", "list", "flag" ]

  connect() {
    this.element.classList.add("is-enhanced")
    this.committedValue = this.selectTarget.value
    this.sync()
    this.close({ restore: false })
    this.outsideClick = this.closeOnOutsideClick.bind(this)
    this.onSubmit = this.commitTyped.bind(this)
    document.addEventListener("click", this.outsideClick)
    this.form = this.element.closest("form")
    this.form?.addEventListener("submit", this.onSubmit)
  }

  disconnect() {
    document.removeEventListener("click", this.outsideClick)
    this.form?.removeEventListener("submit", this.onSubmit)
  }

  keepFocus(event) {
    event.preventDefault()
  }

  onFocus() {
    if (this.suppressOpen) return
    this.open()
    requestAnimationFrame(() => this.inputTarget.select())
  }

  onInput() {
    if (!this.isOpen) this.open()
    this.filter()
    this.highlight(this.visibleOptions()[0])
  }

  open() {
    this.isOpen = true
    this.filter()
    this.listTarget.hidden = false
    this.inputTarget.setAttribute("aria-expanded", "true")
    this.highlight(this.selectedVisibleOption() || this.visibleOptions()[0])
    this.highlightedOption()?.scrollIntoView({ block: "nearest" })
  }

  close({ restore = true } = {}) {
    this.isOpen = false
    this.listTarget.hidden = true
    this.inputTarget.setAttribute("aria-expanded", "false")
    this.inputTarget.removeAttribute("aria-activedescendant")
    this.clearHighlight()
    this.showAllOptions()
    if (restore) this.sync()
  }

  choose(event) {
    event.preventDefault()
    this.commit(event.currentTarget.dataset.value)
    this.close({ restore: false })
    this.suppressOpen = true
    this.inputTarget.focus()
    this.suppressOpen = false
  }

  commit(value) {
    this.selectTarget.value = value
    this.committedValue = value
    this.selectTarget.dispatchEvent(new Event("change", { bubbles: true }))
    this.sync()
  }

  commitTyped() {
    const typed = this.inputTarget.value.trim()
    if (!typed || typed.toLowerCase() === NOT_SPECIFIED.toLowerCase()) {
      this.commit("")
      return
    }

    const exact = this.optionElements().find((item) => item.dataset.value.toLowerCase() === typed.toLowerCase())
    if (exact) {
      this.commit(exact.dataset.value)
      return
    }

    const visibleCountries = this.visibleOptions().filter((item) => item.dataset.value)
    if (visibleCountries.length === 1 && this.queryFilters()) {
      this.commit(visibleCountries[0].dataset.value)
      return
    }

    this.sync()
  }

  sync() {
    const option = this.selectTarget.selectedOptions[0]
    const value = this.selectTarget.value
    this.committedValue = value
    this.inputTarget.value = value ? (option?.textContent.trim() || value) : NOT_SPECIFIED
    const flag = option?.dataset.flag
    if (flag) {
      this.flagTarget.src = flag
      this.flagTarget.hidden = false
      this.element.classList.add("has-flag")
    } else {
      this.flagTarget.hidden = true
      this.flagTarget.removeAttribute("src")
      this.element.classList.remove("has-flag")
    }
    this.optionElements().forEach((item) => {
      item.hidden = false
      item.classList.remove("is-active")
      item.setAttribute("aria-selected", item.dataset.value === value ? "true" : "false")
    })
  }

  filter() {
    const query = this.queryFilters() ? this.inputTarget.value.trim().toLowerCase() : ""
    this.optionElements().forEach((item) => {
      const label = item.textContent.trim().toLowerCase()
      item.hidden = Boolean(query) && !label.includes(query)
    })
  }

  queryFilters() {
    const typed = this.inputTarget.value.trim().toLowerCase()
    if (!typed || typed === NOT_SPECIFIED.toLowerCase()) return false
    return typed !== this.committedLabel().toLowerCase()
  }

  committedLabel() {
    if (!this.committedValue) return NOT_SPECIFIED
    const option = Array.from(this.selectTarget.options).find((item) => item.value === this.committedValue)
    return option?.textContent.trim() || this.committedValue
  }

  inputKey(event) {
    const visible = this.visibleOptions()
    const index = visible.indexOf(this.highlightedOption())

    if (event.key === "ArrowDown") {
      event.preventDefault()
      if (!this.isOpen) this.open()
      else this.highlight(visible[Math.min(index + 1, visible.length - 1)] || visible[0])
    } else if (event.key === "ArrowUp") {
      event.preventDefault()
      if (!this.isOpen) this.open()
      else this.highlight(visible[Math.max(index - 1, 0)] || visible[visible.length - 1])
    } else if (event.key === "Home" && this.isOpen) {
      event.preventDefault()
      this.highlight(visible[0])
    } else if (event.key === "End" && this.isOpen) {
      event.preventDefault()
      this.highlight(visible[visible.length - 1])
    } else if (event.key === "Enter") {
      if (this.isOpen) {
        event.preventDefault()
        const match = this.highlightedOption() || this.exactMatch() || (visible.length === 1 ? visible[0] : null)
        if (match) {
          this.commit(match.dataset.value)
          this.close({ restore: false })
        } else {
          this.commitTyped()
          this.close({ restore: false })
        }
      }
    } else if (event.key === "Escape") {
      event.preventDefault()
      this.close()
    }
  }

  closeOnOutsideClick(event) {
    if (this.element.contains(event.target)) return
    if (this.isOpen || this.inputTarget.value.trim() !== this.committedLabel()) {
      this.commitTyped()
      this.close({ restore: false })
    }
  }

  optionElements() {
    return Array.from(this.listTarget.querySelectorAll("[role=option]"))
  }

  visibleOptions() {
    return this.optionElements().filter((item) => !item.hidden)
  }

  selectedVisibleOption() {
    return this.visibleOptions().find((item) => item.dataset.value === this.selectTarget.value)
  }

  highlightedOption() {
    return this.visibleOptions().find((item) => item.classList.contains("is-active"))
  }

  highlight(option) {
    this.clearHighlight()
    if (!option) {
      this.inputTarget.removeAttribute("aria-activedescendant")
      return
    }
    option.classList.add("is-active")
    if (option.id) this.inputTarget.setAttribute("aria-activedescendant", option.id)
    option.scrollIntoView({ block: "nearest" })
  }

  clearHighlight() {
    this.optionElements().forEach((item) => item.classList.remove("is-active"))
  }

  showAllOptions() {
    this.optionElements().forEach((item) => {
      item.hidden = false
    })
  }

  exactMatch() {
    const typed = this.inputTarget.value.trim().toLowerCase()
    return this.optionElements().find((item) => item.dataset.value.toLowerCase() === typed)
  }
}
