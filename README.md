# OVN SDN Lab

## 1. Chuẩn bị môi trường

- Cài đặt VirtualBox.
- Tải file OVA Part 1 từ Google Drive và import vào VirtualBox.
- Tạo Host-only Network với IP `192.168.56.1`, subnet mask `255.255.255.0` và tắt DHCP Server.
- Kiểm tra Adapter 1 là NAT, Adapter 2 là Host-only.
- Khởi động cả ba máy ảo.

| Máy ảo | Hostname | IP |
|---|---|---|
| central | central | 192.168.56.10 |
| host1 | host1 | 192.168.56.11 |
| host2 | host2 | 192.168.56.12 |

## 2. Kết nối SSH

Mở ba cửa sổ PowerShell trên Windows:

```powershell
ssh sdn@192.168.56.10
ssh sdn@192.168.56.11
ssh sdn@192.168.56.12
```

## 3. Clone repository

Thực hiện trên cả ba máy Ubuntu:

```bash
sudo apt update
sudo apt install -y git
git clone https://github.com/n0thing2c/SDN-Project.git
cd ovn-sdn-lab
```

Thay `<username>` bằng username GitHub của chủ repository. Nếu repository là Private, cần xác thực bằng tài khoản đã được cấp quyền truy cập.

## 4. Part 1 — Cấu hình OVN

Chạy trên cả ba máy:

```bash
bash scripts/part1/configure-chassis.sh
```

Kiểm tra trên central:

```bash
sudo ovn-sbctl show
```

Đảm bảo có đủ ba chassis: central, host1 và host2.

## 5. Part 2 — Logical Switch và Geneve Overlay

Thực hiện theo đúng thứ tự sau:

### Trên central

```bash
bash scripts/part2/setup-central.sh
```

### Trên host1

```bash
bash scripts/part2/setup-host1.sh
```

### Trên host2

```bash
bash scripts/part2/setup-host2.sh
```

## 6. Kiểm tra kết quả

Chạy trên cả ba máy:

```bash
bash scripts/part2/verify.sh
```

Hoặc kiểm tra kết nối thủ công trên host1:

```bash
sudo ip netns exec vm1 ping -c 3 10.0.1.20
```

Kết quả mong đợi: `0% packet loss`.

## 7. Bắt gói tin Geneve

Mở hai terminal SSH vào host1.

Terminal 1:

```bash
sudo tcpdump -i enp0s8 -nn -vv udp port 6081
```

Terminal 2:

```bash
sudo ip netns exec vm1 ping -c 3 10.0.1.20
```

### Lưu file PCAP

Terminal 1:

```bash
sudo tcpdump -i enp0s8 -nn -w ~/geneve.pcap udp port 6081 -c 20
```

Terminal 2:

```bash
sudo ip netns exec vm1 ping -c 10 10.0.1.20
```

Sau khi tcpdump kết thúc:

```bash
sudo chown sdn:sdn ~/geneve.pcap
```

Tải file về Windows bằng PowerShell:

```powershell
scp sdn@192.168.56.11:/home/sdn/geneve.pcap .
```

Mở file bằng Wireshark và sử dụng bộ lọc:

```
geneve && icmp
```

## 8. Khôi phục workload sau khi reboot

Sau khi khởi động lại máy ảo, các network namespace không được duy trì tự động.

Trên host1:

```bash
cd ~/ovn-sdn-lab
bash scripts/part2/setup-host1.sh
```

Trên host2:

```bash
cd ~/ovn-sdn-lab
bash scripts/part2/setup-host2.sh
```

Kiểm tra lại kết nối trước khi tiếp tục các phần sau.

**Lưu ý:** Các script setup-host sẽ xóa và tạo lại workload tương ứng. Không chạy lại tùy tiện nếu đã cấu hình thêm dịch vụ, DHCP hoặc các thiết lập mạng ở Part 3–5.