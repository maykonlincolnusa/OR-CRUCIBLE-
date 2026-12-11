output "nodes" {
  description = "Node name -> role, public and private IP."
  value = {
    for name, inst in oci_core_instance.node : name => {
      role       = var.nodes[name].role
      public_ip  = inst.public_ip
      private_ip = inst.private_ip
    }
  }
}

output "ansible_inventory" {
  description = "Rendered Ansible INI inventory. Usage: terraform output -raw ansible_inventory > ../ansible/inventory/hosts.ini"
  value = join("\n", concat(
    ["[k3s_server]"],
    [for name, inst in oci_core_instance.node : "${name} ansible_host=${inst.public_ip} private_ip=${inst.private_ip}" if var.nodes[name].role == "server"],
    ["", "[k3s_agent]"],
    [for name, inst in oci_core_instance.node : "${name} ansible_host=${inst.public_ip} private_ip=${inst.private_ip}" if var.nodes[name].role == "agent"],
    ["", "[k3s_cluster:children]", "k3s_server", "k3s_agent", ""],
  ))
}
