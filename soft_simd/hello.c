#include <stdio.h>
#include <stdlib.h>
#include <time.h>

int main () {
    printf("~~~~Start~~~~\n");

    float f = 0.554;
    printf("FLOAT IS %f\n", f);
    
    clock_t  tick;
    tick = clock();
    int test = 365;
    int *memory = (int*)malloc(sizeof(int) * test);
    for (int i = 0; i < test; ++i) {
        memory[i] = i+1;
    }
    int sum = 0;
    for (int i = 0; i < test; ++i) {
        sum += memory[i];
    }
    printf("SUM IS %d\n", sum);
    printf("SHOULD BE %d\n", test * (test + 1) / 2);
    return clock() - tick;
}