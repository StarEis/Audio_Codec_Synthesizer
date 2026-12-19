import numpy as np  
import os

MAX_VAL = 1
DATA_WIDTH = 23
TWO_TO_DATA = np.pow(2, DATA_WIDTH)

ADDR_WIDTH = 10
TWO_TO_ADDR = np.pow(2, ADDR_WIDTH)
DEGREE = 360

if(os.path.isfile("test_data.npy")):
  x = np.load("test_data.npy")
else:
  x = np.array([int(np.floor(np.sin((i+0.5) * (np.pi / 2) / TWO_TO_ADDR) * TWO_TO_DATA) - 1) for i in range(TWO_TO_ADDR)])
  np.save("test_Data.npy",x)

rom_Text = f"case(actual_degree_s[9:0])\n"

for i in range(len(x)):
  rom_Text += f"  10'd{i}: sine_o <= actual_degree_s[11] ? ~23'd{x[i]} : 23'd{x[i]};\n"

rom_Text += "endcase"


with open("output.txt", "w", encoding="utf-8") as file:
    file.write(rom_Text)