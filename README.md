# NT548 · Lab 01 — Hạ tầng AWS bằng Terraform và CloudFormation

**Dùng Terraform và CloudFormation để quản lý và triển khai tự động hạ tầng AWS**

- **Môn học:** Công nghệ DevOps và Ứng dụng — NT548
- **Nhóm thực hiện:** Nhóm 1 · Lớp NT548.R11
- **Giảng viên hướng dẫn:** ThS. Lê Anh Tuấn
- **Region mặc định:** `ap-southeast-2` (AWS Sydney)
- **Repository:** [baongdqu/lab1-repo](https://github.com/baongdqu/lab1-repo)

README này hướng dẫn cài đặt, kiểm tra, vận hành và dọn dẹp hạ tầng. Cùng một kiến trúc
VPC hai lớp được cài đặt theo **hai cách độc lập**: Terraform (một root module + 5 module con)
và CloudFormation (một stack cha + 5 nested stack). Chỉ cần chọn một trong hai cách khi triển khai;
không chạy cả hai trong cùng một tài khoản nếu không muốn tạo tài nguyên trùng nhau.

## 1. Kiến trúc

```text
Internet
   │
   ├── Internet Gateway (IGW)
   │        │
   │   Public Route Table ── 0.0.0.0/0 → IGW
   │        │
   │   Public Subnet 10.0.1.0/24  (bật public IP khi launch)
   │        ├── EC2 public (bastion) — SSH :22 chỉ từ IP được khai báo
   │        └── NAT Gateway + Elastic IP
   │                 │
   └──── Private Route Table ── 0.0.0.0/0 → NAT Gateway
                    │
             Private Subnet 10.0.2.0/24 (không cấp public IP)
                    └── EC2 private — SSH :22 chỉ từ Public Security Group
```

| Thành phần | Giá trị / quy tắc |
| :--- | :--- |
| VPC | `10.0.0.0/16`, `lab1-vpc` (Terraform) hoặc `${Name}-vpc` (CloudFormation), bật DNS support + hostnames |
| Public subnet | `10.0.1.0/24`, nằm ở Availability Zone đầu tiên của region; `MapPublicIpOnLaunch=true` |
| Private subnet | `10.0.2.0/24`, cùng AZ đầu tiên; không cấp public IP |
| Internet Gateway | Gắn vào VPC; là đích default route của bảng định tuyến public |
| NAT Gateway | EIP + NAT Gateway đặt trong **public subnet**; là đích default route của bảng định tuyến private |
| Public Route Table | `0.0.0.0/0 → Internet Gateway`, gắn (associate) vào public subnet |
| Private Route Table | `0.0.0.0/0 → NAT Gateway`, gắn vào private subnet |
| Public EC2 Security Group | Chỉ ingress TCP 22 từ các CIDR `/32` của người dùng; egress cho phép tất cả |
| Private EC2 Security Group | Chỉ ingress TCP 22 với **source là Public Security Group** (không mở theo CIDR); egress cho phép tất cả |
| Public EC2 | Amazon Linux 2023, mặc định `t3.micro`; đặt trong public subnet, có public IP |
| Private EC2 | Cùng AMI/instance type/key; đặt trong private subnet, `associate_public_ip_address=false` |
| Default Security Group | Terraform tạo `aws_default_security_group` **không khai báo rule** để vô hiệu hóa toàn bộ truy cập mặc định. CloudFormation chỉ xuất ID của default SG do VPC sinh ra (xem mục 5) |

> **Vì sao gọi là "public/private subnet"?** Bản thân subnet chỉ khác nhau ở route table: public
> trỏ default route ra IGW, private trỏ default route ra NAT. NAT Gateway vẫn phải nằm trong public
> subnet để có đường ra IGW. EC2 private không có public IP nên không thể bị truy cập trực tiếp từ
> Internet; muốn vào phải SSH qua bastion (public EC2) rồi từ đó sang private EC2.

## 2. Cấu trúc repository

```text
lab1-repo/
├── README.md                              # tài liệu này
├── .gitignore                             # bỏ qua .terraform/, *.tfstate*, *.tfvars, *.pem
├── terraform/
│   ├── provider.tf                        # terraform >= 1.6; AWS provider >= 5.0; region + default_tags
│   ├── variable.tf                        # biến đầu vào root
│   ├── main.tf                            # nối 5 module: vpc → nat → route_tables → security_groups → ec2
│   ├── output.tf                          # ID/ IP/ câu lệnh SSH mẫu
│   ├── .terraform.lock.hcl                # khóa provider hashicorp/aws (đã chốt 6.75.0)
│   └── modules/
│       ├── vpc/                           # VPC, 2 subnet, IGW, default SG
│       ├── nat/                           # EIP + NAT Gateway
│       ├── route_tables/                  # 2 route table + 2 association
│       ├── security_groups/               # Public SG + Private SG
│       └── ec2/                           # 2 EC2 instance (AL2023)
├── cloudformation/
│   ├── main.yaml                          # stack cha, ghép 5 nested stack
│   └── nested/
│       ├── vpc.yaml                       # 5 resource: VPC, 2 subnet, IGW, IGW attachment
│       ├── nat.yaml                       # EIP + NAT Gateway
│       ├── route-tables.yaml              # 2 route table, 2 default route, 2 association
│       ├── security-groups.yaml           # 2 Security Group
│       └── ec2.yaml                       # 2 EC2 instance, AMI lấy từ SSM parameter
└── .github/workflows/sync-upstream.yml    # đồng bộ một chiều định kỳ từ repo upstream (xem mục 9)
```

Mã nguồn Terraform chia đúng theo 5 nhóm tài nguyên, mỗi nhóm là một module con độc lập có
`variables`/`outputs`; root module chỉ truyền dữ liệu giữa các module. CloudFormation cũng chia
tương ứng thành 5 nested stack, stack cha chỉ chuyển tham số và lấy output của stack con.

## 3. Yêu cầu trước khi triển khai

- Tài khoản AWS có quyền tạo VPC, subnet, IGW, EIP, NAT Gateway, route table, security group, EC2.
- AWS CLI v2 đã cấu hình credentials (hoặc biến `AWS_PROFILE`/`AWS_ACCESS_KEY_ID`…):
  ```bash
  aws sts get-caller-identity
  aws configure get region   # kỳ vọng: ap-southeast-2 (hoặc vùng bạn chọn)
  ```
- Terraform CLI **>= 1.6** (Terraform không được cài sẵn trong repo này; tải từ
  <https://developer.hashicorp.com/terraform/install>).
- Một **EC2 Key Pair đã tồn tại ở đúng region** (ví dụ tên `lab1-key`) và file private key `.pem`
  tương ứng trên máy. Key pair là tài nguyên theo region; tạo key ở region khác sẽ lỗi khi chạy.
  Có thể tạo mới bằng AWS Console hoặc:
  ```bash
  aws ec2 create-key-pair --region ap-southeast-2 --key-name lab1-key \
    --query 'KeyMaterial' --output text > lab1-key.pem
  # Linux/macOS; trên Windows PowerShell dùng Out-File -Encoding ascii và bảo vệ file.
  chmod 400 lab1-key.pem
  ```
  **Không commit file `.pem`** — `.gitignore` đã chặn `*.pem`.
- Không bắt buộc mở cổng 80/443/HTTP; lab chỉ mở SSH từ dải IP người dùng.

## 4. Triển khai bằng Terraform

### 4.1. Khai báo đầu vào

`variable.tf` của root module có các biến sau:

| Biến | Kiểu | Bắt buộc | Mặc định | Ý nghĩa |
| :--- | :--- | :---: | :--- | :--- |
| `region` | string | Không | `ap-southeast-2` | Region AWS để tạo mọi tài nguyên |
| `name` | string | Không | `lab1` | Tiền tố đặt tên resource/tag (ví dụ `lab1-vpc`) |
| `vpc_cidr` | string | Không | `10.0.0.0/16` | Dải CIDR của VPC |
| `public_subnet_cidr` | string | Không | `10.0.1.0/24` | CIDR public subnet |
| `private_subnet_cidr` | string | Không | `10.0.2.0/24` | CIDR private subnet |
| `my_ip_cidr` | **list(string)** | **Có** | — | Danh sách CIDR `/32` được SSH vào bastion, ví dụ `["203.0.113.10/32"]` |
| `key_name` | string | **Có** | — | Tên EC2 Key Pair đã tồn tại trong region |
| `instance_type` | string | Không | `t3.micro` | Loại instance cho cả hai EC2 |

Tạo file `terraform/terraform.tfvars` (đã nằm trong `.gitignore`, không đưa lên Git):

```hcl
region = "ap-southeast-2"
name   = "lab1"

# Thay bằng IP công khai của máy bạn. Có thể khai báo nhiều /32 trong list.
# Lấy IP: curl https://checkip.amazonaws.com  → thêm hậu tố /32
my_ip_cidr = ["203.0.113.10/32", "198.51.100.25/32"]

key_name      = "lab1-key"
instance_type = "t3.micro"

# Tùy chọn — chỉ đổi nếu không dùng dải mặc định:
# vpc_cidr            = "10.0.0.0/16"
# public_subnet_cidr  = "10.0.1.0/24"
# private_subnet_cidr = "10.0.2.0/24"
```

Không dùng `0.0.0.0/0` cho `my_ip_cidr`; đây là danh sách IP quản trị, không phải CIDR mở công khai.
Nếu không tạo file `terraform.tfvars`, truyền trực tiếp khi chạy:
`-var='my_ip_cidr=["203.0.113.10/32"]' -var='key_name=lab1-key'` (cú pháp shell có thể khác trên PowerShell).

### 4.2. Khởi tạo, xem trước và áp dụng

Chạy từ thư mục `terraform/`:

```bash
cd terraform

terraform init                 # tải provider hashicorp/aws; dùng .terraform.lock.hcl đã commit
terraform fmt -check -recursive # kiểm tra format (bỏ -check nếu muốn tự sửa)
terraform validate             # kiểm tra cú pháp và cấu hình module
terraform plan -out=tfplan     # xem trước; đọc kỹ danh sách resource sẽ tạo
terraform apply tfplan         # áp dụng đúng plan đã xem
```

`terraform.tfvars` được Terraform tự động đọc. Mỗi lần đổi biến hoặc mã nguồn, chạy lại `plan`
trước khi `apply`. Provider `hashicorp/aws` được khóa ở phiên bản **6.75.0** trong
`.terraform.lock.hcl` (ràng buộc `>= 5.0` trong `provider.tf`); `default_tags` gắn
`Project = Lab1-Practice`, `ManagedBy = Terraform` cho các tài nguyên hỗ trợ tag.

### 4.3. Các module Terraform

| Module | Tài nguyên chính | Ghi chú thiết kế |
| :--- | :--- | :--- |
| `modules/vpc` | `aws_vpc.this`, `aws_subnet.public`, `aws_subnet.private`, `aws_internet_gateway.this`, `aws_default_security_group.default` | VPC bật DNS; cả hai subnet ở AZ khả dụng đầu tiên; public subnet `map_public_ip_on_launch=true`; default SG không có rule |
| `modules/nat` | `aws_eip.nat`, `aws_nat_gateway.this` | EIP dạng VPC; NAT đặt trong public subnet; root `depends_on = [module.vpc]` |
| `modules/route_tables` | 2 route table, route `0.0.0.0/0` tương ứng IGW/NAT, 2 association | Public route → IGW, private route → NAT; gắn đúng subnet |
| `modules/security_groups` | Public SG, Private SG | Public ingress :22 từ `my_ip_cidr`; private ingress :22 có `security_groups = [public_sg_id]`; egress `0.0.0.0/0` cho phép ra ngoài (private đi qua NAT) |
| `modules/ec2` | `aws_instance.public`, `aws_instance.private` | AMI AL2023 mới nhất (`owners=["amazon"]`, lọc `al2023-ami-2023*-x86_64`); private đặt `associate_public_ip_address=false`; dùng key pair truyền vào |

Thứ tự phụ thuộc được thể hiện qua output/giá trị truyền giữa các module: VPC cấp subnet/IGW →
NAT cần public subnet → route tables cần VPC, IGW, NAT, hai subnet → security groups cần VPC →
EC2 cần subnet, SG, key. `main.tf` dùng `depends_on` cho NAT (chờ VPC/IGW gắn xong) và EC2 (chờ
route table xong) để tránh thứ tự không mong muốn.

### 4.4. Output và lấy địa chỉ máy

```bash
terraform output
```

Các output chính: `vpc_id`, `public_subnet_id`, `private_subnet_id`, `igw_id`, `default_sg_id`,
`nat_gateway_id`, `nat_public_ip`, `public_route_table_id`, `private_route_table_id`,
`public_sg_id`, `private_sg_id`, `public_instance_public_ip`, `private_instance_private_ip`,
và hai chuỗi gợi ý SSH `ssh_public`, `ssh_private_via_bastion`.

```bash
# Lấy IP public của bastion và IP riêng của EC2 private
terraform output -raw public_instance_public_ip
terraform output -raw private_instance_private_ip

# SSH vào bastion (thay đường dẫn private key cho đúng với máy bạn)
ssh -i ~/.ssh/lab1-key ec2-user@<bastion-public-ip>

# Đứng tại máy bastion rồi SSH tiếp vào EC2 private (hoặc dùng ProxyJump từ máy local)
ssh -J ec2-user@<bastion-public-ip> ec2-user@<private-ip>
```

> `output.tf` đặt sẵn lệnh mẫu `ssh -i ~/.ssh/lab1-key ec2-user@…`; nếu bạn đặt tên hoặc đường dẫn
> private key khác, hãy sửa đường dẫn khi chạy. AWS Key Pair chỉ là tên khóa công khai trên AWS;
> Terraform không tạo/không giữ file `.pem`.
>
> Bastion và EC2 private đều dùng Amazon Linux 2023, user đăng nhập mặc định `ec2-user`. Có thể dùng
> `ssh-add` + `ssh -A` (agent forwarding) hoặc `ssh -J` (ProxyJump) tùy môi trường; lệnh
> `ssh_private_via_bastion` trong output dùng `-J`.

### 4.5. Kiểm thử sau khi apply (Terraform)

Repo hiện chưa có test runner tự động cho AWS (việc tạo NAT Gateway/EC2 có phí nên không chạy
trong CI mặc định). Dùng checklist sau làm **test cases thủ công**; mỗi mục nêu kết quả mong đợi.

| Mã | Kiểm thử | Cách kiểm tra / kết quả mong đợi |
| :---: | :--- | :--- |
| TF-01 | Cú pháp, format, cấu hình hợp lệ | `terraform fmt -check -recursive` trả 0; `terraform validate` → `Success! The configuration is valid.` |
| TF-02 | Plan/apply thành công, không drifts | `terraform apply tfplan` tạo đủ tài nguyên; `terraform plan -detailed-exitcode` sau đó trả mã 0 (`No changes`). |
| TF-03 | VPC + subnet + default SG | `aws ec2 describe-vpcs --vpc-ids "$(terraform output -raw vpc_id)"` thấy CIDR `10.0.0.0/16`; hai subnet cùng VPC, public có `MapPublicIpOnLaunch=true`, private không có; default SG là `terraform output -raw default_sg_id`, không có ingress/egress rule. |
| TF-04 | Route đúng hai chiều | `aws ec2 describe-route-tables --filters Name=vpc-id,Values="$(terraform output -raw vpc_id)"`: public RT có route `0.0.0.0/0 → igw-*`, private RT có `0.0.0.0/0 → nat-*`; các association trỏ đúng subnet. |
| TF-05 | NAT + EIP | `terraform output -raw nat_public_ip` có IP; `describe-nat-gateways` thấy trạng thái `available`, subnet là public subnet. |
| TF-06 | Security Group least privilege | `aws ec2 describe-security-groups --group-ids "$(terraform output -raw public_sg_id)"`: ingress chỉ tcp/22, `IpRanges` là các CIDR `/32` đã khai báo; private SG: ingress chỉ tcp/22 với `UserIdGroupPairs` là public SG, không có `IpRanges`; không có cổng 80/443/0-65535 mở công khai. |
| TF-07 | Public EC2 truy cập được từ Internet | `terraform output -raw public_instance_public_ip` có IP; từ máy đã khai báo IP chạy `ssh -i <private-key> ec2-user@<public-ip>` thành công. |
| TF-08 | Private EC2 không có IP public, chỉ vào qua bastion | `aws ec2 describe-instances --instance-ids <id>`: private instance không có `PublicIpAddress`; SSH trực tiếp từ Internet bị timeout; SSH qua bastion hoặc `ssh -J` thành công. |
| TF-09 | Private EC2 ra Internet qua NAT | Trên private EC2 chạy `curl -sS -m 10 https://checkip.amazonaws.com` → IP trả về trùng `terraform output -raw nat_public_ip` (không phải IP public của bastion). |
| TF-10 | Không commit bí mật/state | `git status --short` không có `.tfstate`, `.tfvars`, `.pem`; `.terraform/` không xuất hiện. |

Ví dụ AWS CLI (bash; thay group ID/instance ID nếu cần):

```bash
VPC_ID=$(terraform output -raw vpc_id)
aws ec2 describe-route-tables --filters Name=vpc-id,Values="$VPC_ID" \
  --query 'RouteTables[].{Name:Tags[?Key==`Name`]|[0].Value,Routes:Routes[].{Dest:DestinationCidrBlock,GW:GatewayId,NAT:NatGatewayId}}' \
  --output table

aws ec2 describe-security-groups --group-ids "$(terraform output -raw private_sg_id)" \
  --query 'SecurityGroups[0].IpPermissions' --output json

aws ec2 describe-instances --filters 'Name=tag:Name,Values=lab1-public-ec2' \
  --query 'Reservations[].Instances[].{Id:InstanceId,PublicIp:PublicIpAddress,PrivateIp:PrivateIpAddress,State:State.Name}' \
  --output table
```

Có thể kiểm tra nhanh trên giao diện AWS Console → VPC → Route tables / Subnets; EC2 → Instances;
EC2 → Security Groups. Khi thử SSH, nhớ dùng đúng private key, đúng user `ec2-user`, và IP nguồn
phải nằm trong `my_ip_cidr` (nếu IP nhà bạn đổi, cập nhật lại rồi `terraform apply`).

### 4.6. Bảo mật, chi phí và giới hạn của bản Terraform

- **SSH bảo vệ hai lớp:** Public SG chỉ mở TCP/22 từ danh sách IP của bạn; Private SG chỉ cho phép
  nguồn là Public SG, không mở CIDR `0.0.0.0/0`. Private EC2 không có public IP nên không có đường
  vào trực tiếp từ Internet.
- **Default SG:** `aws_default_security_group.default` không khai báo ingress/egress → Terraform
  quản lý default SG của VPC ở trạng thái không có rule, giảm rủi ro tài nguyên vô tình dùng default SG.
- **Egress đang mở `0.0.0.0/0`** cho cả hai SG (phục vụ cài package/cập nhật). Khi làm production nên
  thu hẹp egress theo cổng/đích cần thiết (ví dụ chỉ HTTPS/HTTP tới mirror), thêm VPC Flow Logs,
  bật IMDSv2 bắt buộc, gắn SSM Session Manager thay SSH, mã hóa EBS, backup và giám sát.
- **Không nên mở `my_ip_cidr = ["0.0.0.0/0"]`**. Dùng IP hiện tại (`curl https://checkip.amazonaws.com`)
  kèm `/32`; nếu IP thay đổi, cập nhật lại tfvars và apply.
- **State cục bộ:** repo chưa cấu hình remote backend/S3 lock. `.gitignore` chặn `.terraform/`,
  `*.tfstate`, `*.tfstate.*`, `*.tfvars`, `*.pem`; không commit các file này. Khi làm nhóm/production,
  nên dùng S3 backend có mã hóa/versioning và khóa trạng thái (DynamoDB/S3 lockfile).
- **Chi phí:** NAT Gateway tính phí theo giờ + dữ liệu xử lý, EIP, EC2 `t3.micro` và storage cũng có
  thể phát sinh phí. Hạ tầng này chỉ dùng cho lab; **luôn destroy sau khi chụp minh chứng/hết thực hành**
  (xem mục 7). Không bật NAT nếu không cần EC2 private ra Internet.

## 5. Triển khai bằng CloudFormation

### 5.1. Các template và quan hệ

`cloudformation/main.yaml` là stack cha `AWS::CloudFormation::Stack` gồm năm nested stack:

| Nested stack | File | Resource chính |
| :--- | :--- | :--- |
| VPC | `cloudformation/nested/vpc.yaml` | VPC, PublicSubnet, PrivateSubnet, InternetGateway, IGWAttachment; xuất ID VPC/subnet/IGW và default SG |
| NAT | `nested/nat.yaml` | NatEIP, NatGateway (trong public subnet) |
| Route tables | `nested/route-tables.yaml` | PublicRouteTable, PublicDefaultRoute → IGW, PublicSubnetAssociation; PrivateRouteTable, PrivateDefaultRoute → NAT, PrivateSubnetAssociation |
| Security groups | `nested/security-groups.yaml` | Public SG (TCP/22 từ phần tử thứ nhất và thứ hai của `MyIpCidrs`), Private SG (TCP/22, source là Public SG) |
| EC2 | `nested/ec2.yaml` | PublicInstance (bastion), PrivateInstance; AMI AL2023 lấy từ SSM public parameter `/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64` |

Stack cha truyền tham số qua `!Ref`/`!GetAtt` và `Parameters`: `VpcStack` chạy trước để lấy subnet;
`NatStack` nhận `PublicSubnetId`; `RouteTablesStack` nhận VPC, IGW, NAT, hai subnet;
`SecurityGroupsStack` nhận VPC và `MyIpCidrs`; `Ec2Stack` có `DependsOn: RouteTablesStack`, nhận
subnet, key, instance type và hai SG. Không cần nhập tay CIDR trong console nếu dùng default của
template; có thể sửa default `VpcCidr`/`PublicSubnetCidr`/`PrivateSubnetCidr` trong
`nested/vpc.yaml` (stack cha hiện không expose ba tham số này).

### 5.2. Tham số của stack cha

| Parameter | Kiểu | Bắt buộc | Mặc định | Ghi chú |
| :--- | :--- | :---: | :--- | :--- |
| `Name` | String | Không | `lab1-cfn` | Tiền tố tên tag/resource; đổi tên stack nếu chạy song song với bản Terraform |
| `MyIpCidrs` | CommaDelimitedList | **Có** | — | **Phải có đúng hai phần tử** CIDR `/32`, cách nhau dấu phẩy; template dùng `!Select [0, …]` và `!Select [1, …]` cho PublicSG |
| `KeyName` | String | Không | `lab1-key` | Key Pair đã tồn tại trong region; cần đúng tên |
| `InstanceType` | String | Không | `t3.micro` | Loại instance cho cả hai máy |

Ví dụ `MyIpCidrs="203.0.113.10/32,198.51.100.25/32"` (hai IP chỉ là ví dụ, hãy thay IP của bạn).
Nếu chỉ có một IP, hãy lặp lại cùng IP hai lần hoặc sửa `security-groups.yaml` cho linh hoạt hơn;
template hiện giả định chính xác hai phần tử.

### 5.3. Triển khai bằng AWS CLI

Template cha tham chiếu `TemplateURL: nested/vpc.yaml`… (đường dẫn tương đối). Với AWS CLI, cần
đóng gói (`package`) để upload các nested template lên S3 rồi mới `deploy` file đã đóng gói.
S3 bucket phải **đã tồn tại** và ở cùng region với stack. Ví dụ với tên bucket giả định, hãy thay
bằng bucket riêng của bạn (tên bucket S3 là duy nhất toàn cầu):

```bash
# Tạo bucket chứa artifact (nếu chưa có); bỏ qua nếu dùng bucket sẵn có
aws s3 mb s3://<your-lab1-artifact-bucket> --region ap-southeast-2

aws cloudformation package \
  --region ap-southeast-2 \
  --template-file cloudformation/main.yaml \
  --s3-bucket <your-lab1-artifact-bucket> \
  --s3-prefix lab1 \
  --output-template-file /tmp/lab1-packaged.yaml

aws cloudformation deploy \
  --region ap-southeast-2 \
  --template-file /tmp/lab1-packaged.yaml \
  --stack-name lab1-cfn \
  --parameter-overrides \
    Name=lab1-cfn \
    KeyName=lab1-key \
    MyIpCidrs="203.0.113.10/32,198.51.100.25/32" \
  --no-fail-on-empty-changeset
```

> Trên Windows PowerShell, dùng đường dẫn tạm bên ngoài repo (ví dụ `$env:TEMP\lab1-packaged.yaml`)
> thay `/tmp/…`, và kiểm tra quoting của chuỗi `MyIpCidrs="a/32,b/32"`. Không commit
> `packaged`/`/tmp` lên Git; chỉ commit template gốc trong `cloudformation/`. Có thể dùng AWS
> Console (Create stack → Upload template đã packaged) nếu không cài AWS CLI.
>
> Nếu chạy trực tiếp `aws cloudformation deploy --template-file cloudformation/main.yaml` mà không
> packaging, CloudFormation sẽ báo `TemplateURL must be a valid S3 URL` với các nested template.

### 5.4. Output và kiểm tra

Xem output của stack cha:

```bash
aws cloudformation describe-stacks --region ap-southeast-2 --stack-name lab1-cfn \
  --query 'Stacks[0].Outputs' --output table
```

Các output gồm: `VpcId`, `DefaultSecurityGroupId`, `NatPublicIp`, `PublicInstancePublicIp`,
`PrivateInstancePrivateIp`, `SshBastion`, `SshPrivateViaBastion` (hai output cuối là chuỗi lệnh SSH
gợi ý dùng `ssh -A`/`ssh -J`, không chứa private key).

| Mã | Kiểm thử CloudFormation | Kết quả mong đợi |
| :---: | :--- | :--- |
| CFN-01 | `aws cloudformation validate-template --template-file cloudformation/main.yaml` | Trả về thông tin template hợp lệ (lưu ý lệnh này chỉ kiểm tra template chính, không tự package nested). |
| CFN-02 | Stack tạo xong | `describe-stacks` có `StackStatus=CREATE_COMPLETE`; `describe-stack-resources` thấy đủ 5 resource kiểu `AWS::CloudFormation::Stack`; stack con `CREATE_COMPLETE`. |
| CFN-03 | VPC/subnet/default SG | VPC có CIDR `10.0.0.0/16`; public subnet bật `MapPublicIpOnLaunch`, private subnet không; default SG ID xem output `DefaultSecurityGroupId` (VPC sinh sẵn). |
| CFN-04 | Route/NAT | Public RT có default route tới IGW; Private RT có default route tới NAT Gateway vừa tạo; NAT `available` và nằm trong public subnet. |
| CFN-05 | Security Groups | `PublicSG` chỉ có hai ingress TCP/22 tương ứng hai CIDR đã truyền; `PrivateSG` chỉ có ingress TCP/22 với source là PublicSG (không có CIDR rule). Có thể kiểm tra: `aws ec2 describe-security-groups --group-ids <id> --query 'SecurityGroups[0].IpPermissions'`. |
| CFN-06 | SSH public/private | SSH vào public EC2 bằng key `KeyName`, user `ec2-user`, từ IP trong `MyIpCidrs`; private EC2 không có public IP, SSH trực tiếp bị chặn, đi qua bastion/`ssh -J` thành công. |
| CFN-07 | Private ra Internet | Từ private EC2 `curl https://checkip.amazonaws.com` trả về IP trùng output `NatPublicIp`. |
| CFN-08 | Không bí mật trong Git | Không có key `.pem`, file `packaged` hay credential AWS nào được track; not commit template artifact. |

### 5.5. So sánh nhanh với bản Terraform

| Điểm | Terraform | CloudFormation |
| :--- | :--- | :--- |
| Đơn vị module | 5 module con dùng `variable`/`output` | 5 nested stack dùng `Parameters`/`Outputs` |
| Default Security Group | Tạo resource `aws_default_security_group` và quản lý về trạng thái **không rule** | VPC sinh default SG; template xuất `DefaultSecurityGroupId` nhưng **không xóa/không thêm rule** cho default SG. Nếu muốn khóa default SG, cần bổ sung resource hoặc thao tác thủ công — điểm khác với Terraform. |
| Số IP SSH public | Danh sách `list(string)` linh hoạt (1 hoặc nhiều) | Bắt buộc **đúng 2** phần tử trong `MyIpCidrs` |
| AMI | Data source `aws_ami` lọc AL2023 mới nhất | SSM parameter public `/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64` |
| CIDR VPC | Có biến root cho VPC/public/private subnet | Có default trong nested `vpc.yaml`; stack cha chưa hở tham số để override (sửa template nếu cần) |
| Vòng đời | State local, destroy bằng `terraform destroy` | Stack quản lý bởi CloudFormation, xóa bằng `delete-stack` |

Cả hai bản đều dùng Public SG cho EC2 bastion và Private SG cho EC2 private, cùng bật DNS cho VPC,
cùng AL2023 và không cấu hình user-data. Không chạy đồng thời hai bản trong cùng account/region nếu
không đổi `name`/`Name`, `KeyName`, CIDR và tên stack để tránh trùng tài nguyên hoặc trùng GroupName.

## 6. Kiểm thử chung và giới hạn

- **Test case trong README:** mục 4.5 và 5.4 là test case thủ công có tiêu chí rõ ràng cho từng
  dịch vụ (VPC, subnet, IGW, default SG, route table, NAT, security group, EC2, SSH private).
  Chạy trên một tài khoản AWS lab/ít quyền, ghi lại output/ảnh cho báo cáo; không chạy các test
  tạo tài nguyên trên account production.
- **Chưa có test tự động chạy trong GitHub Actions:** workflow duy nhất hiện tại là đồng bộ nguồn
  (mục 9), không chạy `terraform validate`/`cfn-lint`/deploy vì cần credential AWS và phát sinh chi phí.
  Đề xuất bổ sung CI tĩnh (`terraform fmt -check`, `terraform validate`, `cfn-lint`) và test plan
  với credential giả/không tạo NAT nếu dự án phát triển tiếp.
- **Không có backend từ xa:** state Terraform nằm tại máy chạy; mất state sẽ mất khả năng quản lý
  tài nguyên bằng Terraform. Không chia sẻ state thô vì có thể chứa thông tin tài nguyên; nếu lưu trữ
  phải dùng backend mã hóa/khóa phù hợp.
- **Không mở HTTP/HTTPS:** lab chỉ kiểm tra SSH; web server chưa cài. Muốn public web cần thêm
  ingress ở Public SG (hạn chế cổng/CIDR) và cấu hình application.
- **Chi phí:** NAT Gateway và EIP có phí theo giờ; sau buổi lab hãy destroy cả hai bản. Kiểm tra
  AWS Billing → Cost Explorer sau khi xóa để chắc chắn không còn tài nguyên tính phí.

## 7. Dọn dẹp tài nguyên

Chọn đúng cách bạn đã triển khai; tốt nhất dọn ngay sau khi kiểm chứng xong.

### Terraform

```bash
cd terraform
terraform destroy
# Terraform đọc terraform.tfvars như lúc apply, hỏi xác nhận rồi xóa theo thứ tự phụ thuộc.
```

Sau khi destroy, kiểm tra: `terraform state list` rỗng; AWS EC2 → NAT Gateways không còn NAT
`lab1-nat`; Elastic IP đã release; EC2 instances đã terminated; route tables/subnet/VPC đã mất.
Có thể xóa `.terraform/` và file `tfplan` cục bộ nếu muốn; không xóa mã nguồn.

### CloudFormation

```bash
aws cloudformation delete-stack --region ap-southeast-2 --stack-name lab1-cfn
aws cloudformation wait stack-delete-complete --region ap-southeast-2 --stack-name lab1-cfn
```

CloudFormation xóa các nested stack theo stack cha. Nếu bạn đã tạo bucket artifact riêng, kiểm tra
và xóa các object/phiên bản template đã upload trong bucket đó (thao tác S3 này không tự xảy ra khi
xóa stack), sau đó có thể xóa bucket. Nếu không cần nữa, xóa Key Pair `lab1-key` (chỉ sau khi
chắc chắn không dùng ở stack/instance khác) và private key `.pem` trên máy.

> Cảnh báo: `terraform destroy` và `aws cloudformation delete-stack` là hành động phá hủy tài nguyên
> thật trên AWS. Kiểm tra kỹ account/region/stack name trước khi chạy.

## 8. Xử lý sự cố thường gặp

| Triệu chứng | Nguyên nhân thường gặp | Cách xử lý |
| :--- | :--- | :--- |
| `No valid credential sources found` / `Unable to locate credentials` | AWS CLI chưa cấu hình hoặc profile env chưa đúng | `aws sts get-caller-identity`; cấu hình `aws configure`/`AWS_PROFILE`; Terraform dùng credential chain giống AWS CLI. |
| `InvalidKeyPair.NotFound` | `key_name`/`KeyName` không tồn tại ở đúng region | Tạo key pair ở region đang dùng hoặc đổi tên; kiểm tra `aws ec2 describe-key-pairs --region ap-southeast-2`. |
| SSH timeout hoặc `Permission denied (publickey)` | IP công khai thay đổi; sai key; sai user; private key quá rộng quyền | Cập nhật `my_ip_cidr`/`MyIpCidrs` bằng IP hiện tại (`curl https://checkip.amazonaws.com` + `/32`) và apply/update stack; kiểm tra key pair/public key; dùng `ec2-user`; `chmod 400` trên Linux/macOS. |
| Không SSH thẳng được vào EC2 private | EC2 private không có public IP; Private SG chỉ mở từ Public SG — đây là thiết kế bảo mật | Dùng bastion hoặc `ssh -J ec2-user@<bastion-ip> ec2-user@<private-ip>`; kiểm tra PublicSG là source của PrivateSG. |
| EC2 private không ra được Internet | NAT chưa available, route private chưa trỏ NAT, hoặc private subnet chưa associate route table | `describe-nat-gateways`, `describe-route-tables`; bảo đảm `PrivateDefaultRoute → nat-*`, private RT đã gắn private subnet; NAT phải nằm public subnet. |
| CloudFormation báo `TemplateURL must be a valid S3 URL` | Deploy `main.yaml` với `TemplateURL: nested/…` mà chưa upload nested template | Chạy `aws cloudformation package` để tạo file packaged trên S3 rồi `deploy` file packaged; giữ nguyên cấu trúc `nested/`. |
| CloudFormation lỗi `InvalidParameterValue` ở `MyIpCidrs` | Truyền không đúng 2 phần tử hoặc CIDR sai định dạng | Truyền đúng hai CIDR `/32` cách nhau dấu phẩy, ví dụ `203.0.113.10/32,198.51.100.25/32`; nếu chỉ có một IP dùng `a/32,a/32` hoặc sửa template. |
| `terraform init` lỗi lock file/provider | Bản Terraform quá cũ hoặc không có mạng tải provider | Dùng Terraform >= 1.6, kiểm tra mạng; `.terraform.lock.hcl` ghim provider 6.75.0; không xóa lock nếu không cố ý nâng cấp. |
| Terraform plan vẫn báo thay đổi sau apply | Tham số biến đổi, drift ngoài, hoặc resource chưa ổn định | Chạy `terraform plan` đọc kỹ; tránh sửa tay trên Console sau khi Terraform quản lý; nếu cố ý sửa tay hãy import/đồng bộ lại. |

## 9. Đồng bộ nguồn tự động (upstream sync)

`.github/workflows/sync-upstream.yml` là workflow **một chiều** merge `main` của
`gooderday1805/devops_practice_lab01` vào `main` của repository này:

- Kích hoạt theo lịch `cron: */15 * * * *` (GitHub có thể trì hoãn) và `workflow_dispatch` (chạy ngay).
- Job `sync` chỉ chạy trên nhánh `main`, checkout đầy đủ lịch sử, fetch `upstream/main`, kiểm tra
  `git merge-base --is-ancestor`: nếu upstream đã là tổ tiên thì bỏ qua; nếu chưa thì
  `git merge --no-edit` và push `HEAD:main`.
- Nếu merge xung đột, workflow hủy merge và dừng với lỗi, **không push đè**; cần xử lý xung đột thủ công.
- Workflow dùng `permissions: contents: write` và `concurrency` nhóm `sync-upstream-main` để tránh
  hai lần sync chạy chồng nhau.

Vì repo có thể nhận commit upstream theo chu kỳ, khi thay đổi README/mã nguồn trực tiếp trên repo
này hãy tạo nhánh/commit rõ ràng và kiểm tra sau đồng bộ; không force-push hoặc viết lại lịch sử
`main` mà chưa phối hợp. Nếu bạn là người duy trì upstream, hãy cập nhật thay đổi nguồn tại
`gooderday1805/devops_practice_lab01` để tránh bị merge ngược/vòng lặp.

## 10. Tài liệu tham khảo

- [AWS — VPC, subnet, route table, Internet Gateway, NAT Gateway](https://docs.aws.amazon.com/vpc/latest/userguide/what-is-amazon-vpc.html)
- [AWS — EC2 Security Groups](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/ec2-security-groups.html)
- [Terraform — AWS provider](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [Terraform — Modules overview](https://developer.hashicorp.com/terraform/language/modules)
- [AWS CloudFormation — Nested stacks](https://docs.aws.amazon.com/AWSCloudFormation/latest/UserGuide/using-cfn-nested-stacks.html)
- [AWS CloudFormation — `aws cloudformation package` / `deploy`](https://docs.aws.amazon.com/cli/latest/reference/cloudformation/)
- [Amazon Linux 2023 — SSM public parameter](https://docs.aws.amazon.com/linux/al2023/ug/what-is-amazon-linux.html)
