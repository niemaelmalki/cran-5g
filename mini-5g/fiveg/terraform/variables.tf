variable "ue_count" {
  type    = number
  default = 3
  validation {
    condition     = var.ue_count >= 1 && var.ue_count <= 5 && floor(var.ue_count) == var.ue_count
    error_message = "ue_count doit etre un entier de 1 a 5."
  }
}
