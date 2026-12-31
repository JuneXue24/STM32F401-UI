#include <stdint.h>
typedef enum { ERROR=0,SUCCESS=1 } ErrorStatus;
#define GPIOB 1u
#define GPIO_Pin_12 4096u
#define GPIO_Pin_14 16384u
void GPIO_SetBits(unsigned port,unsigned pin);
void GPIO_ResetBits(unsigned port,unsigned pin);
