-- =====================================================================
-- Agri Connect (G11)
-- Part 1: schema (tables, views, constraint triggers)
-- =====================================================================
DROP DATABASE IF EXISTS AgriConnect;
CREATE DATABASE AgriConnect;
USE AgriConnect;

CREATE TABLE ProductCategory (
    CategoryID   INT          NOT NULL AUTO_INCREMENT,
    CategoryName VARCHAR(50)  NOT NULL,
    Description  VARCHAR(255),
    CONSTRAINT pk_productcategory PRIMARY KEY (CategoryID),
    CONSTRAINT uq_category_name   UNIQUE (CategoryName)
);

CREATE TABLE ProduceType (
    ProduceID     INT         NOT NULL AUTO_INCREMENT,
    Name          VARCHAR(50) NOT NULL,
    BaseUnit      VARCHAR(10) NOT NULL,
    ShelfLifeDays INT         NOT NULL,
    CategoryID    INT         NOT NULL,
    CONSTRAINT pk_producetype PRIMARY KEY (ProduceID),
    CONSTRAINT chk_baseunit   CHECK (BaseUnit IN ('Kg', 'Ton')),
    CONSTRAINT chk_shelflife  CHECK (ShelfLifeDays > 0),
    CONSTRAINT fk_producetype_category FOREIGN KEY (CategoryID)
        REFERENCES ProductCategory (CategoryID)
        ON UPDATE CASCADE ON DELETE RESTRICT
);

-- Farmer (FD1)
CREATE TABLE Farmer (
    FarmerID  INT          NOT NULL AUTO_INCREMENT,
    FirstName VARCHAR(40)  NOT NULL,
    LastName  VARCHAR(40)  NOT NULL,
    Location  VARCHAR(100) NOT NULL,
    FarmSize  DECIMAL(8,2),
    CONSTRAINT pk_farmer PRIMARY KEY (FarmerID),
    CONSTRAINT chk_farmsize CHECK (FarmSize > 0)
);

CREATE TABLE FarmerPhone (
    Phone    VARCHAR(15) NOT NULL,
    FarmerID INT         NOT NULL,
    CONSTRAINT pk_farmerphone PRIMARY KEY (Phone),
    CONSTRAINT fk_farmerphone_farmer FOREIGN KEY (FarmerID)
        REFERENCES Farmer (FarmerID)
        ON UPDATE CASCADE ON DELETE CASCADE
);

-- Buyer (FD3)
CREATE TABLE Buyer (
    BuyerID         INT          NOT NULL AUTO_INCREMENT,
    FirstName       VARCHAR(40)  NOT NULL,
    LastName        VARCHAR(40)  NOT NULL,
    Phone           VARCHAR(15)  NOT NULL,
    DeliveryAddress VARCHAR(255) NOT NULL,
    BuyerType       VARCHAR(10)  NOT NULL,
    CONSTRAINT pk_buyer PRIMARY KEY (BuyerID),
    CONSTRAINT chk_buyertype CHECK (BuyerType IN ('Consumer', 'Retailer', 'Wholesaler'))
);

-- DeliveryAgent (FD12, FD13: AgentID and VehicleNo are both keys)
CREATE TABLE DeliveryAgent (
    AgentID            INT         NOT NULL AUTO_INCREMENT,
    Name               VARCHAR(80) NOT NULL,
    VehicleNo          VARCHAR(15) NOT NULL,
    AvailabilityStatus VARCHAR(10) NOT NULL DEFAULT 'Available',
    CONSTRAINT pk_deliveryagent PRIMARY KEY (AgentID),
    CONSTRAINT uq_vehicleno UNIQUE (VehicleNo),
    CONSTRAINT chk_agent_status CHECK (AvailabilityStatus IN ('Available', 'On Duty', 'Offline'))
);

-- InventoryBatch (FD7)
CREATE TABLE InventoryBatch (
    BatchID      INT           NOT NULL AUTO_INCREMENT,
    QtyAvailable DECIMAL(10,2) NOT NULL,
    PricePerUnit DECIMAL(10,2) NOT NULL,
    HarvestDate  DATE          NOT NULL,
    FarmerID     INT           NOT NULL,
    ProduceID    INT           NOT NULL,
    CONSTRAINT pk_inventorybatch PRIMARY KEY (BatchID),
    CONSTRAINT chk_qty_available CHECK (QtyAvailable >= 0),
    CONSTRAINT chk_price         CHECK (PricePerUnit > 0),
    CONSTRAINT fk_batch_farmer FOREIGN KEY (FarmerID)
        REFERENCES Farmer (FarmerID)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_batch_produce FOREIGN KEY (ProduceID)
        REFERENCES ProduceType (ProduceID)
        ON UPDATE CASCADE ON DELETE RESTRICT
);

-- Orders (FD8)
CREATE TABLE Orders (
    OrderID      INT         NOT NULL AUTO_INCREMENT,
    OrderDate    DATETIME    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    Status       VARCHAR(10) NOT NULL DEFAULT 'Pending',
    BuyerID      INT         NOT NULL,
    AgentID      INT,
    AssignedDate DATE,
    CONSTRAINT pk_orders PRIMARY KEY (OrderID),
    CONSTRAINT chk_order_status CHECK (Status IN ('Pending', 'Confirmed', 'Shipped', 'Delivered', 'Cancelled')),
    CONSTRAINT chk_order_assignment CHECK (
        (AgentID IS NULL AND AssignedDate IS NULL)
        OR (AgentID IS NOT NULL AND AssignedDate IS NOT NULL)),
    CONSTRAINT fk_orders_buyer FOREIGN KEY (BuyerID)
        REFERENCES Buyer (BuyerID)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_orders_agent FOREIGN KEY (AgentID)
        REFERENCES DeliveryAgent (AgentID)
);

-- OrderItem (FD9: the M:N relationship Includes)
CREATE TABLE OrderItem (
    OrderID    INT           NOT NULL,
    BatchID    INT           NOT NULL,
    QtyOrdered DECIMAL(10,2) NOT NULL,
    Subtotal   DECIMAL(12,2) NOT NULL,
    CONSTRAINT pk_orderitem PRIMARY KEY (OrderID, BatchID),
    CONSTRAINT chk_qty_ordered CHECK (QtyOrdered > 0),
    CONSTRAINT chk_subtotal    CHECK (Subtotal > 0),
    CONSTRAINT fk_item_order FOREIGN KEY (OrderID)
        REFERENCES Orders (OrderID)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_item_batch FOREIGN KEY (BatchID)
        REFERENCES InventoryBatch (BatchID)
        ON UPDATE CASCADE ON DELETE RESTRICT
);

-- Payment (FD10, FD11: PaymentID and OrderID are both keys)
CREATE TABLE Payment (
    PaymentID        INT           NOT NULL AUTO_INCREMENT,
    PaymentMethod    VARCHAR(20)   NOT NULL,
    AmountPaid       DECIMAL(12,2) NOT NULL,
    PaymentTimestamp DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    OrderID          INT           NOT NULL,
    CONSTRAINT pk_payment PRIMARY KEY (PaymentID),
    CONSTRAINT uq_payment_order UNIQUE (OrderID),
    CONSTRAINT chk_amount_paid CHECK (AmountPaid > 0),
    CONSTRAINT fk_payment_order FOREIGN KEY (OrderID)
        REFERENCES Orders (OrderID)
        ON UPDATE CASCADE ON DELETE CASCADE
);

-- Review (FD14: weak entity, key = owner key + partial key)
CREATE TABLE Review (
    OrderID       INT          NOT NULL,
    ReviewNo      INT          NOT NULL,
    Rating        TINYINT      NOT NULL,
    ReviewComment VARCHAR(500),
    DatePosted    DATE         NOT NULL DEFAULT (CURRENT_DATE),
    CONSTRAINT pk_review PRIMARY KEY (OrderID, ReviewNo),
    CONSTRAINT chk_reviewno CHECK (ReviewNo > 0),
    CONSTRAINT chk_rating   CHECK (Rating BETWEEN 1 AND 5),
    CONSTRAINT fk_review_order FOREIGN KEY (OrderID)
        REFERENCES Orders (OrderID)
        ON UPDATE CASCADE ON DELETE CASCADE
);

-- Derived attribute ExpiryDate = HarvestDate + ShelfLifeDays
CREATE VIEW vw_InventoryBatch AS
SELECT b.BatchID, b.FarmerID, b.ProduceID, b.QtyAvailable, b.PricePerUnit, b.HarvestDate,
       DATE_ADD(b.HarvestDate, INTERVAL p.ShelfLifeDays DAY) AS ExpiryDate
FROM   InventoryBatch b
JOIN   ProduceType p ON p.ProduceID = b.ProduceID;

-- Derived attribute TotalAmount = sum of the order's Subtotals
CREATE VIEW vw_OrderTotal AS
SELECT o.OrderID, o.OrderDate, o.Status, o.BuyerID, o.AgentID, o.AssignedDate,
       COALESCE(SUM(i.Subtotal), 0) AS TotalAmount
FROM   Orders o
LEFT JOIN OrderItem i ON i.OrderID = o.OrderID
GROUP BY o.OrderID, o.OrderDate, o.Status, o.BuyerID, o.AgentID, o.AssignedDate;

DELIMITER $$

-- A batch cannot be listed with QtyAvailable of zero or less
CREATE TRIGGER trg_batch_listing_qty
BEFORE INSERT ON InventoryBatch
FOR EACH ROW
BEGIN
    IF NEW.QtyAvailable <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'An InventoryBatch cannot be listed with QtyAvailable of zero or less';
    END IF;
END$$

-- A review must be tied to a completed (Delivered) order
CREATE TRIGGER trg_review_delivered_order
BEFORE INSERT ON Review
FOR EACH ROW
BEGIN
    IF (SELECT Status FROM Orders WHERE OrderID = NEW.OrderID) <> 'Delivered' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A Review can only be written for a Delivered order';
    END IF;
END$$

DELIMITER ;


-- =====================================================================
-- Agri Connect (G11) - Phase 3
-- Part 2: sample records for all 11 tables
-- Parents are inserted before children so every foreign key resolves.
-- =====================================================================
USE AgriConnect;

INSERT INTO ProductCategory (CategoryID, CategoryName, Description) VALUES
    (1, 'Fruits',     'Fresh fruits sold by weight'),
    (2, 'Vegetables', 'Fresh leafy and root vegetables'),
    (3, 'Grains',     'Cereal grains such as wheat and rice'),
    (4, 'Spices',     'Whole and dried spices');

INSERT INTO ProduceType (ProduceID, Name, BaseUnit, ShelfLifeDays, CategoryID) VALUES
    (1, 'Apple',        'Kg',   45, 1),
    (2, 'Banana',       'Kg',    7, 1),
    (3, 'Tomato',       'Kg',   10, 2),
    (4, 'Onion',        'Kg',   90, 2),
    (5, 'Potato',       'Kg',  120, 2),
    (6, 'Basmati Rice', 'Kg',  365, 3),
    (7, 'Wheat',        'Ton', 240, 3),
    (8, 'Red Chilli',   'Kg',  180, 4);

INSERT INTO Farmer (FarmerID, FirstName, LastName, Location, FarmSize) VALUES
    (1, 'Gurpreet', 'Singh',  'Ludhiana, Punjab',          12.50),
    (2, 'Ramesh',   'Patil',  'Nashik, Maharashtra',        8.00),
    (3, 'Anita',    'Thakur', 'Shimla, Himachal Pradesh',   4.75),
    (4, 'Suresh',   'Yadav',  'Karnal, Haryana',           15.00),
    (5, 'Lakshmi',  'Reddy',  'Guntur, Andhra Pradesh',     6.25),
    (6, 'Harjeet',  'Kaur',   'Rupnagar, Punjab',           3.50);  -- registered, no batch yet

INSERT INTO FarmerPhone (Phone, FarmerID) VALUES
    ('9815012345', 1),
    ('9876501234', 1),   -- Gurpreet has two phones (multivalued attribute)
    ('9822045678', 2),
    ('9418067890', 3),
    ('8988012345', 3),   -- Anita has two phones
    ('9896034567', 4),
    ('9849056789', 5),
    ('9779023456', 6);

INSERT INTO Buyer (BuyerID, FirstName, LastName, Phone, DeliveryAddress, BuyerType) VALUES
    (1, 'Aarav', 'Sharma',   '9810011111', 'B-12, Sector 21, Rohini, New Delhi',          'Consumer'),
    (2, 'Priya', 'Mehta',    '9820022222', 'Shop 4, Linking Road, Bandra, Mumbai',        'Retailer'),
    (3, 'Rohit', 'Bansal',   '9888033333', 'Plot 7, Grain Market, Sector 26, Chandigarh', 'Wholesaler'),
    (4, 'Neha',  'Sharma',   '9810011111', 'B-12, Sector 21, Rohini, New Delhi',          'Consumer'), -- same household as Aarav
    (5, 'Vikram','Malhotra', '9915055555', 'SCO 45, Phase 7, Mohali',                     'Wholesaler'),
    (6, 'Sneha', 'Iyer',     '9840066666', '22, 3rd Cross, Indiranagar, Bengaluru',       'Consumer'); -- no order yet

INSERT INTO DeliveryAgent (AgentID, Name, VehicleNo, AvailabilityStatus) VALUES
    (1, 'Manoj Kumar',   'PB10AB4521', 'On Duty'),
    (2, 'Sandeep Rawat', 'HR05CD7788', 'Available'),
    (3, 'Imran Khan',    'DL3CEF1290', 'On Duty'),
    (4, 'Deepak Verma',  'PB65GH3344', 'Offline');   -- no delivery yet

INSERT INTO InventoryBatch (BatchID, QtyAvailable, PricePerUnit, HarvestDate, FarmerID, ProduceID) VALUES
    ( 1,   10.00, 24500.00, '2026-04-18', 1, 7),   -- Wheat (Ton)
    ( 2, 2200.00,    95.00, '2026-10-20', 1, 6),   -- Basmati Rice
    ( 3, 1500.00,    28.00, '2026-10-25', 2, 4),   -- Onion
    ( 4,  540.00,    22.00, '2026-11-01', 2, 3),   -- Tomato
    ( 5,  780.00,   130.00, '2026-09-28', 3, 1),   -- Apple (price raised from 120 to 130)
    ( 6,  400.00,   140.00, '2026-10-10', 3, 1),   -- Apple, second batch of the same farmer
    ( 7, 2800.00,    18.00, '2026-10-30', 4, 5),   -- Potato
    ( 8,    6.00, 23800.00, '2026-04-22', 4, 7),   -- Wheat (Ton)
    ( 9,  450.00,   210.00, '2026-10-12', 5, 8),   -- Red Chilli
    (10,  900.00,    35.00, '2026-11-03', 5, 2);   -- Banana

INSERT INTO Orders (OrderID, OrderDate, Status, BuyerID, AgentID, AssignedDate) VALUES
    (1, '2026-11-01 10:15:00', 'Delivered', 1, 1,    '2026-11-01'),
    (2, '2026-11-02 14:40:00', 'Delivered', 2, 2,    '2026-11-02'),
    (3, '2026-11-03 09:05:00', 'Delivered', 3, 1,    '2026-11-03'),
    (4, '2026-11-06 18:20:00', 'Shipped',   5, 3,    '2026-11-07'),
    (5, '2026-11-08 11:30:00', 'Confirmed', 4, NULL, NULL),
    (6, '2026-11-09 16:45:00', 'Pending',   1, NULL, NULL),
    (7, '2026-11-10 12:00:00', 'Cancelled', 2, NULL, NULL);

-- Subtotal = QtyOrdered x PricePerUnit at the time of ordering
INSERT INTO OrderItem (OrderID, BatchID, QtyOrdered, Subtotal) VALUES
    (1,  3,   5.00,   140.00),
    (1,  4,   5.00,   110.00),
    (1,  5,  10.00,  1200.00),      -- apple bought at 120.00 per Kg
    (2,  3, 200.00,  5600.00),
    (2,  4,  60.00,  1320.00),
    (2,  7, 150.00,  2700.00),
    (3,  1,   2.00, 49000.00),
    (3,  2, 300.00, 28500.00),
    (4,  8,   1.50, 35700.00),
    (4,  9,  50.00, 10500.00),
    (5,  5,  10.00,  1300.00),      -- same batch and quantity, bought at 130.00
    (5, 10,   6.00,   210.00),
    (6,  2,  10.00,   950.00),
    (6,  6,   5.00,   700.00),
    (7,  9,  20.00,  4200.00);

-- Orders 6 (Pending) and 7 (Cancelled) have no payment: Order is partial in Generates
INSERT INTO Payment (PaymentID, PaymentMethod, AmountPaid, PaymentTimestamp, OrderID) VALUES
    (1, 'UPI',            1450.00, '2026-11-01 10:17:22', 1),
    (2, 'Net Banking',    9620.00, '2026-11-02 14:45:10', 2),
    (3, 'Bank Transfer', 77500.00, '2026-11-03 09:30:00', 3),
    (4, 'Bank Transfer', 46200.00, '2026-11-06 18:35:41', 4),
    (5, 'Card',           1510.00, '2026-11-08 11:32:05', 5);

-- Reviews only for Delivered orders (trigger trg_review_delivered_order)
INSERT INTO Review (OrderID, ReviewNo, Rating, ReviewComment, DatePosted) VALUES
    (1, 1, 5, 'Apples were fresh and crisp, well packed',     '2026-11-03'),
    (1, 2, 4, 'Tomatoes good, one onion bag slightly torn',   '2026-11-04'),
    (2, 1, 4, 'Good quality stock for the shop, on time',     '2026-11-04'),
    (3, 1, 5, 'Wheat and basmati exactly as listed',          '2026-11-06');

-- Number of sample rows now held by each table
SELECT 'ProductCategory' AS TableName, COUNT(*) AS RowsInserted FROM ProductCategory
UNION ALL SELECT 'ProduceType',    COUNT(*) FROM ProduceType
UNION ALL SELECT 'Farmer',         COUNT(*) FROM Farmer
UNION ALL SELECT 'FarmerPhone',    COUNT(*) FROM FarmerPhone
UNION ALL SELECT 'Buyer',          COUNT(*) FROM Buyer
UNION ALL SELECT 'DeliveryAgent',  COUNT(*) FROM DeliveryAgent
UNION ALL SELECT 'InventoryBatch', COUNT(*) FROM InventoryBatch
UNION ALL SELECT 'Orders',         COUNT(*) FROM Orders
UNION ALL SELECT 'OrderItem',      COUNT(*) FROM OrderItem
UNION ALL SELECT 'Payment',        COUNT(*) FROM Payment
UNION ALL SELECT 'Review',         COUNT(*) FROM Review;


-- =====================================================================
-- Part 3: log tables, functions, stored procedures, cursors, triggers
-- =====================================================================
USE AgriConnect;

-- ---------------------------------------------------------------------
-- Log table 1: every failed call of the two error-handling procedures
-- ---------------------------------------------------------------------
CREATE TABLE ErrorLog (
    LogID        INT          NOT NULL AUTO_INCREMENT,
    ProcName     VARCHAR(40)  NOT NULL,
    ErrState     CHAR(5)      NOT NULL,
    ErrorNo      INT          NOT NULL,
    ErrorMessage VARCHAR(255) NOT NULL,
    CallArgs     VARCHAR(120),
    LoggedAt     DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_errorlog PRIMARY KEY (LogID)
);

-- ---------------------------------------------------------------------
-- Log table 2: every change of a batch price (written by a trigger)
-- ---------------------------------------------------------------------
CREATE TABLE PriceHistory (
    ChangeID  INT           NOT NULL AUTO_INCREMENT,
    BatchID   INT           NOT NULL,
    OldPrice  DECIMAL(10,2) NOT NULL,
    NewPrice  DECIMAL(10,2) NOT NULL,
    ChangePct DECIMAL(6,2)  NOT NULL,
    ChangedBy VARCHAR(80)   NOT NULL,
    ChangedAt DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_pricehistory PRIMARY KEY (ChangeID),
    CONSTRAINT fk_pricehistory_batch FOREIGN KEY (BatchID)
        REFERENCES InventoryBatch (BatchID)
        ON UPDATE CASCADE ON DELETE CASCADE
);

DELIMITER $$

-- =====================================================================
-- FUNCTION 1: fn_order_total
-- Total value of an order = sum of its Subtotals (the derived attribute
-- TotalAmount). Returns NULL when the order does not exist, so callers
-- can tell "no such order" apart from "order with no items" (0.00).
-- =====================================================================
CREATE FUNCTION fn_order_total(p_order_id INT)
RETURNS DECIMAL(12,2)
READS SQL DATA
BEGIN
    IF NOT EXISTS (SELECT 1 FROM Orders WHERE OrderID = p_order_id) THEN
        RETURN NULL;
    END IF;
    RETURN (SELECT COALESCE(SUM(Subtotal), 0)
            FROM   OrderItem
            WHERE  OrderID = p_order_id);
END$$

DELIMITER ;

DELIMITER $$

-- =====================================================================
-- FUNCTION 2: fn_days_to_expiry
-- Days left before a batch expires, counted from p_on_date
-- (ExpiryDate = HarvestDate + ShelfLifeDays). Negative = already expired.
-- p_on_date = NULL means today. Returns NULL for an unknown batch.
-- =====================================================================
CREATE FUNCTION fn_days_to_expiry(p_batch_id INT, p_on_date DATE)
RETURNS INT
READS SQL DATA
BEGIN
    RETURN (SELECT DATEDIFF(DATE_ADD(b.HarvestDate, INTERVAL p.ShelfLifeDays DAY),
                            COALESCE(p_on_date, CURDATE()))
            FROM   InventoryBatch b
            JOIN   ProduceType p ON p.ProduceID = b.ProduceID
            WHERE  b.BatchID = p_batch_id);
END$$

DELIMITER ;

DELIMITER $$

-- =====================================================================
-- STORED PROCEDURE 1 (error handling): sp_add_order_item
-- Adds one line to a Pending order. The subtotal is taken at today's
-- price (price snapshot) and the quantity is removed from the batch's
-- stock in the same transaction, so both happen or neither does.
-- Errors: a 1062 handler for a repeated batch, a general SQLEXCEPTION
-- handler for everything else; both roll back and write to ErrorLog.
-- =====================================================================
CREATE PROCEDURE sp_add_order_item(IN p_order_id INT,
                                   IN p_batch_id INT,
                                   IN p_qty      DECIMAL(10,2))
MODIFIES SQL DATA
BEGIN
    DECLARE v_status VARCHAR(10);
    DECLARE v_stock  DECIMAL(10,2);
    DECLARE v_price  DECIMAL(10,2);
    DECLARE v_unit   VARCHAR(10);
    DECLARE v_days   INT;
    DECLARE v_msg    VARCHAR(255);
    DECLARE v_state  CHAR(5);
    DECLARE v_errno  INT;
    DECLARE v_args   VARCHAR(120) DEFAULT CONCAT('order=', IFNULL(p_order_id, 'NULL'),
                                                 ', batch=', IFNULL(p_batch_id, 'NULL'),
                                                 ', qty=', IFNULL(p_qty, 'NULL'));

    -- Handler 1 (specific error code): the batch is already a line of this
    -- order, i.e. duplicate primary key (OrderID, BatchID) in OrderItem
    DECLARE EXIT HANDLER FOR 1062
    BEGIN
        ROLLBACK;
        SET v_msg = CONCAT('Batch ', p_batch_id, ' is already in order ', p_order_id,
                           '; one line per batch is allowed');
        INSERT INTO ErrorLog (ProcName, ErrState, ErrorNo, ErrorMessage, CallArgs)
        VALUES ('sp_add_order_item', '23000', 1062, v_msg, v_args);
        SIGNAL SQLSTATE '23000' SET MYSQL_ERRNO = 1062, MESSAGE_TEXT = v_msg;
    END;

    -- Handler 2 (any other error, including the business-rule SIGNALs below):
    -- read the error, undo the transaction, log it, pass it on to the caller
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1
            v_state = RETURNED_SQLSTATE, v_errno = MYSQL_ERRNO, v_msg = MESSAGE_TEXT;
        ROLLBACK;
        INSERT INTO ErrorLog (ProcName, ErrState, ErrorNo, ErrorMessage, CallArgs)
        VALUES ('sp_add_order_item', v_state, v_errno, v_msg, v_args);
        RESIGNAL;
    END;

    IF p_qty IS NULL OR p_qty <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Quantity ordered must be greater than zero';
    END IF;

    START TRANSACTION;

    -- the order must exist and still be Pending (row locked until COMMIT)
    IF NOT EXISTS (SELECT 1 FROM Orders WHERE OrderID = p_order_id) THEN
        SET v_msg = CONCAT('Order ', p_order_id, ' does not exist');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
    SELECT Status INTO v_status FROM Orders WHERE OrderID = p_order_id FOR UPDATE;
    IF v_status <> 'Pending' THEN
        SET v_msg = CONCAT('Order ', p_order_id, ' is ', v_status,
                           '; items can be added only to a Pending order');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    -- the batch must exist, be unexpired and hold enough stock
    -- (row locked, so two buyers cannot both take the last kilograms)
    IF NOT EXISTS (SELECT 1 FROM InventoryBatch WHERE BatchID = p_batch_id) THEN
        SET v_msg = CONCAT('Batch ', p_batch_id, ' does not exist');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
    SELECT b.QtyAvailable, b.PricePerUnit, p.BaseUnit
    INTO   v_stock, v_price, v_unit
    FROM   InventoryBatch b
    JOIN   ProduceType p ON p.ProduceID = b.ProduceID
    WHERE  b.BatchID = p_batch_id
    FOR UPDATE OF b;

    SET v_days = fn_days_to_expiry(p_batch_id, CURDATE());
    IF v_days < 0 THEN
        SET v_msg = CONCAT('Batch ', p_batch_id, ' expired on ',
                           DATE_ADD(CURDATE(), INTERVAL v_days DAY), ' and cannot be sold');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
    IF p_qty > v_stock THEN
        SET v_msg = CONCAT('Only ', v_stock, ' ', v_unit, ' left in batch ', p_batch_id,
                           '; ', p_qty, ' ', v_unit, ' requested');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    -- both changes inside one transaction
    INSERT INTO OrderItem (OrderID, BatchID, QtyOrdered, Subtotal)
    VALUES (p_order_id, p_batch_id, p_qty, ROUND(p_qty * v_price, 2));
    UPDATE InventoryBatch
    SET    QtyAvailable = QtyAvailable - p_qty
    WHERE  BatchID = p_batch_id;

    COMMIT;

    SELECT p_order_id AS OrderID, p_batch_id AS BatchID, p_qty AS QtyOrdered, v_unit AS Unit,
           v_price AS PricePerUnit, ROUND(p_qty * v_price, 2) AS Subtotal,
           v_stock - p_qty AS StockLeft, fn_order_total(p_order_id) AS OrderTotal;
END$$

DELIMITER ;

DELIMITER $$

-- =====================================================================
-- STORED PROCEDURE 2 (error handling): sp_record_payment
-- Records the payment of an order and confirms it (Pending -> Confirmed)
-- in one transaction. The amount must equal fn_order_total exactly.
-- A second payment for the same order hits UNIQUE (OrderID) = error 1062.
-- =====================================================================
CREATE PROCEDURE sp_record_payment(IN p_order_id INT,
                                   IN p_method   VARCHAR(20),
                                   IN p_amount   DECIMAL(12,2))
MODIFIES SQL DATA
BEGIN
    DECLARE v_status VARCHAR(10);
    DECLARE v_total  DECIMAL(12,2);
    DECLARE v_msg    VARCHAR(255);
    DECLARE v_state  CHAR(5);
    DECLARE v_errno  INT;
    DECLARE v_args   VARCHAR(120) DEFAULT CONCAT('order=', IFNULL(p_order_id, 'NULL'),
                                                 ', method=', IFNULL(p_method, 'NULL'),
                                                 ', amount=', IFNULL(p_amount, 'NULL'));

    -- Handler 1 (specific error code): the order already has a payment
    DECLARE EXIT HANDLER FOR 1062
    BEGIN
        ROLLBACK;
        SET v_msg = CONCAT('Order ', p_order_id, ' is already paid (PaymentID ',
                           (SELECT PaymentID FROM Payment WHERE OrderID = p_order_id), ')');
        INSERT INTO ErrorLog (ProcName, ErrState, ErrorNo, ErrorMessage, CallArgs)
        VALUES ('sp_record_payment', '23000', 1062, v_msg, v_args);
        SIGNAL SQLSTATE '23000' SET MYSQL_ERRNO = 1062, MESSAGE_TEXT = v_msg;
    END;

    -- Handler 2 (any other error): roll back, log, pass the error on
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1
            v_state = RETURNED_SQLSTATE, v_errno = MYSQL_ERRNO, v_msg = MESSAGE_TEXT;
        ROLLBACK;
        INSERT INTO ErrorLog (ProcName, ErrState, ErrorNo, ErrorMessage, CallArgs)
        VALUES ('sp_record_payment', v_state, v_errno, v_msg, v_args);
        RESIGNAL;
    END;

    IF p_method IS NULL OR p_method NOT IN ('UPI', 'Card', 'Net Banking', 'Bank Transfer') THEN
        SET v_msg = CONCAT('Payment method ', IFNULL(p_method, 'NULL'), ' is not accepted');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    START TRANSACTION;

    IF NOT EXISTS (SELECT 1 FROM Orders WHERE OrderID = p_order_id) THEN
        SET v_msg = CONCAT('Order ', p_order_id, ' does not exist');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
    SELECT Status INTO v_status FROM Orders WHERE OrderID = p_order_id FOR UPDATE;
    IF v_status = 'Cancelled' THEN
        SET v_msg = CONCAT('Order ', p_order_id, ' is Cancelled and cannot be paid');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    SET v_total = fn_order_total(p_order_id);
    IF v_total = 0 THEN
        SET v_msg = CONCAT('Order ', p_order_id, ' has no items to pay for');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
    IF p_amount IS NULL OR p_amount <> v_total THEN
        SET v_msg = CONCAT('Amount ', IFNULL(p_amount, 'NULL'),
                           ' does not match the order total ', v_total);
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    INSERT INTO Payment (PaymentMethod, AmountPaid, OrderID)
    VALUES (p_method, p_amount, p_order_id);
    UPDATE Orders SET Status = 'Confirmed'
    WHERE  OrderID = p_order_id AND Status = 'Pending';

    COMMIT;

    SELECT p.PaymentID, p.OrderID, p.PaymentMethod, p.AmountPaid, o.Status AS OrderStatus
    FROM   Payment p
    JOIN   Orders o ON o.OrderID = p.OrderID
    WHERE  p.OrderID = p_order_id;
END$$

DELIMITER ;

DELIMITER $$

-- =====================================================================
-- CURSOR 1: sp_cancel_order
-- Cancels a Pending or Confirmed order. Cursor cur_items walks the
-- order's lines one by one and returns each quantity to its batch.
-- The whole cancellation is one transaction. Output: one row per line
-- returned, then a summary with the refund due (if the order was paid).
-- =====================================================================
CREATE PROCEDURE sp_cancel_order(IN p_order_id INT)
MODIFIES SQL DATA
BEGIN
    DECLARE v_done    INT DEFAULT 0;
    DECLARE v_status  VARCHAR(10);
    DECLARE v_batch   INT;
    DECLARE v_produce VARCHAR(50);
    DECLARE v_unit    VARCHAR(10);
    DECLARE v_qty     DECIMAL(10,2);
    DECLARE v_lines   INT DEFAULT 0;
    DECLARE v_msg     VARCHAR(255);

    DECLARE cur_items CURSOR FOR
        SELECT oi.BatchID, pt.Name, pt.BaseUnit, oi.QtyOrdered
        FROM   OrderItem oi
        JOIN   InventoryBatch ib ON ib.BatchID = oi.BatchID
        JOIN   ProduceType pt    ON pt.ProduceID = ib.ProduceID
        WHERE  oi.OrderID = p_order_id
        ORDER BY oi.BatchID;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    DROP TEMPORARY TABLE IF EXISTS tmp_cancel_lines;
    CREATE TEMPORARY TABLE tmp_cancel_lines (
        BatchID     INT,
        Produce     VARCHAR(50),
        QtyReturned DECIMAL(10,2),
        Unit        VARCHAR(10),
        StockBefore DECIMAL(10,2),
        StockAfter  DECIMAL(10,2)
    );

    START TRANSACTION;

    IF NOT EXISTS (SELECT 1 FROM Orders WHERE OrderID = p_order_id) THEN
        SET v_msg = CONCAT('Order ', p_order_id, ' does not exist');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
    SELECT Status INTO v_status FROM Orders WHERE OrderID = p_order_id FOR UPDATE;
    IF v_status NOT IN ('Pending', 'Confirmed') THEN
        SET v_msg = CONCAT('Order ', p_order_id, ' is ', v_status,
                           '; only a Pending or Confirmed order can be cancelled');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;

    OPEN cur_items;
    return_stock: LOOP
        FETCH cur_items INTO v_batch, v_produce, v_unit, v_qty;
        IF v_done = 1 THEN
            LEAVE return_stock;
        END IF;

        UPDATE InventoryBatch
        SET    QtyAvailable = QtyAvailable + v_qty
        WHERE  BatchID = v_batch;

        INSERT INTO tmp_cancel_lines
        SELECT v_batch, v_produce, v_qty, v_unit, QtyAvailable - v_qty, QtyAvailable
        FROM   InventoryBatch
        WHERE  BatchID = v_batch;

        SET v_lines = v_lines + 1;
    END LOOP return_stock;
    CLOSE cur_items;

    UPDATE Orders SET Status = 'Cancelled' WHERE OrderID = p_order_id;

    COMMIT;

    SELECT * FROM tmp_cancel_lines ORDER BY BatchID;
    SELECT p_order_id AS OrderID, v_status AS OldStatus, 'Cancelled' AS NewStatus,
           v_lines AS LinesReturned,
           COALESCE((SELECT AmountPaid FROM Payment WHERE OrderID = p_order_id), 0.00) AS RefundDue;
    DROP TEMPORARY TABLE tmp_cancel_lines;
END$$

DELIMITER ;

DELIMITER $$

-- =====================================================================
-- CURSOR 2: sp_expiry_markdown
-- Daily freshness run over the stock. Cursor cur_batches visits every
-- batch that still has stock and expires within p_window_days of
-- p_on_date (NULL = today), most urgent first:
--   * already expired -> withdrawn from sale (QtyAvailable set to 0)
--   * expiring soon   -> price reduced by p_discount_pct percent
-- Price cuts are written to PriceHistory by trg_batch_price_history.
-- =====================================================================
CREATE PROCEDURE sp_expiry_markdown(IN p_on_date        DATE,
                                    IN p_window_days    INT,
                                    IN p_discount_pct   DECIMAL(5,2))
MODIFIES SQL DATA
BEGIN
    DECLARE v_done      INT DEFAULT 0;
    DECLARE v_on        DATE DEFAULT COALESCE(p_on_date, CURDATE());
    DECLARE v_batch     INT;
    DECLARE v_produce   VARCHAR(50);
    DECLARE v_unit      VARCHAR(10);
    DECLARE v_qty       DECIMAL(10,2);
    DECLARE v_price     DECIMAL(10,2);
    DECLARE v_days      INT;
    DECLARE v_new_price DECIMAL(10,2);

    DECLARE cur_batches CURSOR FOR
        SELECT b.BatchID, p.Name, p.BaseUnit, b.QtyAvailable, b.PricePerUnit,
               fn_days_to_expiry(b.BatchID, v_on) AS DaysLeft
        FROM   InventoryBatch b
        JOIN   ProduceType p ON p.ProduceID = b.ProduceID
        WHERE  b.QtyAvailable > 0
          AND  fn_days_to_expiry(b.BatchID, v_on) <= p_window_days
        ORDER BY DaysLeft, b.BatchID;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_window_days IS NULL OR p_window_days < 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The window must be zero or more days';
    END IF;
    IF p_discount_pct IS NULL OR p_discount_pct <= 0 OR p_discount_pct >= 100 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The discount must be more than 0 and less than 100 percent';
    END IF;

    DROP TEMPORARY TABLE IF EXISTS tmp_markdown;
    CREATE TEMPORARY TABLE tmp_markdown (
        BatchID     INT,
        Produce     VARCHAR(60),
        DaysLeft    INT,
        Action      VARCHAR(30),
        StockBefore DECIMAL(10,2),
        StockAfter  DECIMAL(10,2),
        OldPrice    DECIMAL(10,2),
        NewPrice    DECIMAL(10,2)
    );

    START TRANSACTION;

    OPEN cur_batches;
    each_batch: LOOP
        FETCH cur_batches INTO v_batch, v_produce, v_unit, v_qty, v_price, v_days;
        IF v_done = 1 THEN
            LEAVE each_batch;
        END IF;

        IF v_days < 0 THEN
            -- expired: take the batch off sale, keep the row for order history
            UPDATE InventoryBatch SET QtyAvailable = 0 WHERE BatchID = v_batch;
            INSERT INTO tmp_markdown
            VALUES (v_batch, CONCAT(v_produce, ' (', v_unit, ')'), v_days,
                    'Expired: withdrawn', v_qty, 0.00, v_price, v_price);
        ELSE
            -- expiring soon: clearance price
            SET v_new_price = ROUND(v_price * (100 - p_discount_pct) / 100, 2);
            UPDATE InventoryBatch SET PricePerUnit = v_new_price WHERE BatchID = v_batch;
            INSERT INTO tmp_markdown
            VALUES (v_batch, CONCAT(v_produce, ' (', v_unit, ')'), v_days,
                    CONCAT('Near expiry: -',
                           TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM p_discount_pct)), '%'),
                    v_qty, v_qty, v_price, v_new_price);
        END IF;
    END LOOP each_batch;
    CLOSE cur_batches;

    COMMIT;

    SELECT * FROM tmp_markdown ORDER BY DaysLeft, BatchID;
    SELECT v_on AS RunDate,
           SUM(Action LIKE 'Expired%') AS BatchesWithdrawn,
           SUM(Action LIKE 'Near%')    AS BatchesDiscounted,
           ROUND(COALESCE(SUM(IF(Action LIKE 'Expired%', StockBefore * OldPrice, 0)), 0), 2)
                                       AS StockValueWrittenOff
    FROM   tmp_markdown;
    DROP TEMPORARY TABLE tmp_markdown;
END$$

DELIMITER ;

DELIMITER $$

-- =====================================================================
-- TRIGGER 1: trg_order_status_flow (BEFORE UPDATE ON Orders)
-- An order may only move along its life cycle:
--   Pending -> Confirmed -> Shipped -> Delivered
--   Pending or Confirmed -> Cancelled
-- Confirmed needs a payment row, Shipped needs an assigned agent.
-- Values outside the five statuses are left to CHECK chk_order_status.
-- =====================================================================
CREATE TRIGGER trg_order_status_flow
BEFORE UPDATE ON Orders
FOR EACH ROW
BEGIN
    DECLARE v_msg VARCHAR(255);

    IF NEW.Status <> OLD.Status
       AND NEW.Status IN ('Pending', 'Confirmed', 'Shipped', 'Delivered', 'Cancelled') THEN

        IF NOT (   (OLD.Status = 'Pending'   AND NEW.Status IN ('Confirmed', 'Cancelled'))
                OR (OLD.Status = 'Confirmed' AND NEW.Status IN ('Shipped', 'Cancelled'))
                OR (OLD.Status = 'Shipped'   AND NEW.Status = 'Delivered')) THEN
            SET v_msg = CONCAT('Order ', OLD.OrderID, ' cannot move from ',
                               OLD.Status, ' to ', NEW.Status);
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
        END IF;

        IF NEW.Status = 'Confirmed'
           AND NOT EXISTS (SELECT 1 FROM Payment WHERE OrderID = NEW.OrderID) THEN
            SET v_msg = CONCAT('Order ', OLD.OrderID, ' cannot be Confirmed before it is paid');
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
        END IF;

        IF NEW.Status = 'Shipped' AND NEW.AgentID IS NULL THEN
            SET v_msg = CONCAT('Order ', OLD.OrderID,
                               ' cannot be Shipped before a delivery agent is assigned');
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
        END IF;
    END IF;
END$$

DELIMITER ;

DELIMITER $$

-- =====================================================================
-- TRIGGER 2: trg_batch_price_history (AFTER UPDATE ON InventoryBatch)
-- Every change of PricePerUnit is recorded with the old price, the new
-- price, the change in percent, who made it and when. Stock-only
-- updates are not logged.
-- =====================================================================
CREATE TRIGGER trg_batch_price_history
AFTER UPDATE ON InventoryBatch
FOR EACH ROW
BEGIN
    IF NEW.PricePerUnit <> OLD.PricePerUnit THEN
        INSERT INTO PriceHistory (BatchID, OldPrice, NewPrice, ChangePct, ChangedBy)
        VALUES (NEW.BatchID, OLD.PricePerUnit, NEW.PricePerUnit,
                ROUND((NEW.PricePerUnit - OLD.PricePerUnit) * 100 / OLD.PricePerUnit, 2),
                USER());
    END IF;
END$$

DELIMITER ;
