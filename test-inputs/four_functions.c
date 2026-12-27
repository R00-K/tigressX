#include <stdio.h>

int initialize_network(int a, int b) {
    int sum = a + b;
    return (sum % 2 == 0) ? sum * 2 : sum + 3;
}

int cleanup_network(int value) {
    int adjusted = value - 7;
    if (adjusted < 0) {
        return -adjusted;
    }
    return adjusted / 2 + 5;
}

int close_connection(int value) {
    int result = value * 3;
    if (result > 20) {
        result -= 4;
    } else {
        result += 9;
    }
    return result;
}

int test_payload(int value) {
    int result = value ^ 0x5a;
    return (result & 1) ? result + 11 : result - 6;
}

int main(void) {
    int r1 = initialize_network(7, 5);
    int r2 = cleanup_network(r1);
    int r3 = close_connection(r2);
    int r4 = test_payload(r3);

    printf("initialize_network=%d\n", r1);
    printf("cleanup_network=%d\n", r2);
    printf("close_connection=%d\n", r3);
    printf("test_payload=%d\n", r4);
    return 0;
}
