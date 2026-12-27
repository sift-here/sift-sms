/// The tab an SMS is sorted into. Starred is a flag, not a category.
enum SmsCategory { personal, transactions, promotions }

/// A finer label inside a tab. Only Transactions uses it today.
enum SmsSub { otp, service, government }

/// Bumped whenever the rules change, so stored results can be re-sorted.
const int classifierVersion = 1;
