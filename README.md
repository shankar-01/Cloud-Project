
# MNIST Digit Recognition Inference Infrastructure (Terraform + Flask + OpenStack)
**Group Number: 34**

This project demonstrates an end-to-end deployment of a digit recognition Flask application using OpenStack infrastructure managed with Terraform. The app uses a trained CNN model to predict handwritten digits (MNIST), stores the input image in AWS S3, and logs the prediction metadata in DynamoDB.

---

## 🌐 Deployed Application

- **URL**: [http://10.32.6.239/](http://10.32.6.239/)
- **Type**: Public Floating IP assigned to the Load Balancer
- **Cloud Platform**: Deployed on **OpenStack**
- **Database**: **AWS DynamoDB**
- **Image Storage**: **AWS S3 Bucket** (`ai-inference-image-storage`)

---

## 🧠 Application Overview

- **Framework**: Flask (served via Gunicorn)
- **Model**: CNN trained on the MNIST dataset (`mnist_cnn_model.h5`)
- **Input**: JSON with 28x28 grayscale image array
- **Output**: Predicted digit + uploaded image S3 URL
- **Logging**: Each prediction is logged in DynamoDB with timestamp and image URI

---

## ☁️ Infrastructure Overview (Terraform + OpenStack)

### 🛠️ Provisioned Components

| Resource Type                  | Name / Purpose |
|-------------------------------|----------------|
| **Key Pair**                  | `my-terraform-pubkey` – SSH access |
| **Security Group**            | `my-terraform-secgroup` – Allows HTTP (80) & SSH (22) |
| **Network**                   | `my-terraform-network-1` |
| **Subnet**                    | `my-terraform-subnet-1` – CIDR: `192.168.255.0/24` |
| **Router Interface**          | Attach subnet to router |
| **VM Instances**              | 2+ app instances (based on `instance_count`) |
| **Load Balancer**             | Round-robin HTTP LB for all instances |
| **Floating IPs**              | For load balancer and instance[0] for SSH |
| **User Data**                 | Installs dependencies, pulls code from GitHub, sets up `.env`, and starts Gunicorn server |

---

### 🔁 Load Balancer

- **Method**: ROUND_ROBIN
- **Listener**: HTTP on port 80
- **Health Monitor**: Checks `/` endpoint
- **Members**: All created instances using their internal fixed IPs

---

## 🧪 Flask API Endpoints

| Endpoint              | Method | Description |
|-----------------------|--------|-------------|
| `/predict`            | POST   | Accepts 28x28 image array JSON and returns prediction and S3 URI |
| `/predictions`        | GET    | Returns latest 5 prediction logs from DynamoDB |
| `/`                   | GET    | Serves static `index.html` |

---

## 📦 AWS Integration

- **S3 Bucket**: `ai-inference-image-storage`
  - Stores uploaded digit images in `inputs/`
- **DynamoDB Table**: `mnist_predictions`
  - Logs `{ timestamp, s3_uri, prediction }` for each inference

`.env` file is dynamically created in the VM:
```dotenv
AWS_ACCESS_KEY_ID=...
AWS_SECRET_ACCESS_KEY=...
AWS_DEFAULT_REGION=eu-north-1
```

---

## 🧾 Access Instructions

- **SSH into instance[0]**:
  ```bash
  ssh -i ~/.ssh/id_rsa ubuntu@<output ssh_debug_instance_ip>
  ```

- **Application URL**:
  ```
  http://10.32.6.239/  ← (Floating IP of Load Balancer)
  ```

---

## 👨‍💻 Team Members

| Name               | Email                                               | Matriculation No. | FD Number   |
|--------------------|-----------------------------------------------------|--------------------|-------------|
| Shankar Lal        | shankar.lal@informatik.hs-fulda.de                  | 1567546            | fd0003371   |
| Ali Sher           | ali.sher@informatik.hs-fulda.de                     | 1568543            | fd0003381   |
| Avishkar Potale    | avishkar-sanjay.potale@informatik.hs-fulda.de       | 1576302            | fd0003912   |
| Danish Mahmood Ali | danish-mahmood.ali@informatik.hs-fulda.de           | 1573132            | fd0003902   |



---

## 📁 App Repository Structure

```
Number_Detector_CC/
│
├── app.py              # Flask backend
├── mnist_cnn_model.h5  # Trained model
├── requirements.txt    # Python dependencies
├── static/
│   └── index.html      # Basic frontend UI
```
