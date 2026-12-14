variable "my_ip" {
  description = "My public IP address, for HTTP access to the app"
  type        = string
}

variable "alert_email" {
  description = "Email address that receives security alarm notifications"
  type        = string

}