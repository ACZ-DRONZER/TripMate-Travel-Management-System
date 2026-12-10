// TripMate Frontend Interactive Scripts

document.addEventListener("DOMContentLoaded", function () {
    // 1. Set minimum date for all travel date inputs to Today
    const today = new Date().toISOString().split("T")[0];
    document.querySelectorAll(".travel-date-input").forEach(function (input) {
        if (!input.getAttribute("min")) {
            input.setAttribute("min", today);
        }
        if (!input.value) {
            input.value = today;
        }
    });

    // 2. Handle Passenger Count Change in Booking Modals
    document.querySelectorAll(".modal-passengers-select").forEach(function (select) {
        select.addEventListener("change", function () {
            const count = parseInt(this.value, 10) || 1;
            const unitPrice = parseFloat(this.dataset.price) || 0;
            const targetTotalId = this.dataset.targetTotal;
            const targetContainerId = this.dataset.targetContainer;

            // Update Total Fare Display
            if (targetTotalId) {
                const totalElem = document.getElementById(targetTotalId);
                if (totalElem) {
                    const total = count * unitPrice;
                    totalElem.textContent = `₹${Math.round(total)}`;
                }
            }

            // Update Dynamic Passenger Inputs
            if (targetContainerId) {
                const container = document.getElementById(targetContainerId);
                if (container) {
                    const existingInputs = container.querySelectorAll("input");
                    const currentValues = Array.from(existingInputs).map(inp => inp.value);

                    container.innerHTML = "";
                    for (let i = 0; i < count; i++) {
                        const val = currentValues[i] || (i === 0 ? (currentValues[0] || "") : "");
                        const input = document.createElement("input");
                        input.type = "text";
                        input.name = "passenger_names";
                        input.className = "form-control mb-2";
                        input.placeholder = `Passenger ${i + 1} Full Name`;
                        input.value = val;
                        input.required = true;
                        container.appendChild(input);
                    }
                }
            }
        });
    });

    // 3. Auto dismiss flash alerts after 5 seconds
    setTimeout(function () {
        document.querySelectorAll(".alert-dismissible").forEach(function (alert) {
            const bsAlert = bootstrap.Alert.getOrCreateInstance(alert);
            if (bsAlert) {
                bsAlert.close();
            }
        });
    }, 5000);
});
