# Запуск стенда

[main.tf](main.tf) создаёт сеть, две подсети, группы безопасности и три ВМ. Две ВМ запускают [HTTP-сервер на Python](cloud-init.yaml.tftpl), третья нужна для проверки доступа. [alb.tf](alb.tf) подключает серверы к балансировщику.

Нужны Terraform 1.5 или новее из ветки 1.x, настроенный Yandex Cloud CLI и ключ SSH. Перед запуском выберите каталог в `yc` и настройте оповещение о расходах. ВМ и балансировщик платные.

Перейдите в папку `hw4` и задайте параметры подключения.

```bash
export YC_CLOUD_ID="$(yc config get cloud-id)"
export YC_FOLDER_ID="$(yc config get folder-id)"
export YC_TOKEN="$(yc iam create-token)"
export TF_CLI_CONFIG_FILE="$PWD/terraform.rc"
cp terraform.tfvars.example terraform.tfvars
```

В `terraform.tfvars` укажите свой публичный IPv4 с маской `/32` и путь к открытому ключу SSH.

```bash
terraform init
terraform plan -out=hw4.plan
terraform apply hw4.plan
terraform output
```

Чтобы с проверочной ВМ можно было обращаться к публичному адресу балансировщика, добавьте в `terraform.tfvars` параметр `verification_lb_ipv4` со значением `lb_ip` в кавычках. Примените изменение командой `terraform apply`.

Эта команда отправляет 20 запросов на балансировщик с компьютера.

```bash
LB=$(terraform output -raw lb_ip)
for i in {1..20}; do curl -fsS --max-time 5 "http://$LB/"; done
```

После проверок удалите созданные ресурсы.

```bash
terraform destroy
```
