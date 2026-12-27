#include <stdio.h>

int initialize_network(int x) {
    return (x * 3) + 2;
}

int cleanup_network(int x) {
    return (x % 2 == 0) ? x / 2 : x + 5;
}

int close_connection(int x) {
    return (x > 20) ? x - 11 : x * 2;
}

int test_payload(int x) {
    return (x ^ 0x2a) + 7;
}

int free_test_memory(int x) {
    return x - 4;
}

int inspect_memory(int x) {
    return (x & 3) == 0 ? x + 9 : x - 6;
}

int allocate_test_memory(int x) {
    return x * x + 1;
}

int copy_test_data(int x) {
    return (x << 1) | 1;
}

int send_request(int x) {
    return (x % 5 == 0) ? x / 5 : x + 12;
}

int receive_response(int x) {
    return x * 2 - 3;
}

int connect_server(int x) {
    return (x < 100) ? x + 21 : x - 21;
}

int find_header_end(int x) {
    return (x & 1) ? x + 14 : x / 2;
}

int parse_response(int x) {
    return (x % 3 == 0) ? x / 3 : x * 3;
}

int process_response(int x) {
    return (x > 50) ? x - 25 : x + 25;
}

int main(void) {
    int value = initialize_network(6);
    value = cleanup_network(value);
    value = close_connection(value);
    value = test_payload(value);
    value = free_test_memory(value);
    value = inspect_memory(value);
    value = allocate_test_memory(value);
    value = copy_test_data(value);
    value = send_request(value);
    value = receive_response(value);
    value = connect_server(value);
    value = find_header_end(value);
    value = parse_response(value);
    value = process_response(value);

    printf("final_value=%d\n", value);
    return 0;
}
