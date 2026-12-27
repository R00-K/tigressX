#include <stdio.h>

int initialize_network(int a, int b) {
    int product = a * b;
    if (product > 30) {
        return product - 9;
    }
    return product + 4;
}

int cleanup_network(int value) {
    int result = value / 3;
    return (value % 3 == 0) ? result + 8 : result - 2;
}

int close_connection(int value) {
    int result = (value << 1) ^ 0x13;
    if (result & 4) {
        result += 7;
    }
    return result;
}

int test_payload(int value) {
    int result = value - 17;
    if (result < 0) {
        result = -result + 2;
    } else {
        result = result * 2;
    }
    return result;
}

int main(void) {
    int r1 = initialize_network(8, 6);
    int r2 = cleanup_network(r1);
    int r3 = close_connection(r2);
    int r4 = test_payload(r3);

    printf("initialize_network=%d\n", r1);
    printf("cleanup_network=%d\n", r2);
    printf("close_connection=%d\n", r3);
    printf("test_payload=%d\n", r4);
    return 0;
}
