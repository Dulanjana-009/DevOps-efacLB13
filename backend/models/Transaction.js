const mongoose = require("mongoose");

const transactionSchema = new mongoose.Schema(
  {
    transactionId: {
      type: String,
      unique: true,
    },
    member: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      required: true,
    },
    book: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "Book",
      required: true,
    },
    borrowDate: {
      type: Date,
      default: Date.now,
    },
    dueDate: {
      type: Date,
      required: true,
    },
    returnDate: {
      type: Date,
      default: null,
    },
  },
  { timestamps: true }
);

  transactionSchema.pre("save", async function () {
  if (!this.transactionId) {
    const last = await mongoose
      .model("Transaction")
      .findOne()
      .sort({ createdAt: -1, _id: -1 })
      .select("transactionId");

    const nextNumber = last ? parseInt(last.transactionId.slice(1), 10) + 1 : 1;
    this.transactionId = `T${String(nextNumber).padStart(4, "0")}`;
    }
  });

module.exports = mongoose.model("Transaction", transactionSchema);
