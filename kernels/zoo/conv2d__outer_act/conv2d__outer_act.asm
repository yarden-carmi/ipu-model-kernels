{# Gather spatial samples into lane rows, then convolve each output channel. #}
SET LR0 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
SET LR13 CR0 ; SET LR15 CR0 ;;
INC LR15 128 ;;
tile:
  BGE.S LR12 {{ cr.odims }}.H zero_tile ;;
  SET LR7 CR0 ; SET LR8 CR0 ; SET LR14 CR0 ;;
input_channel:
  SET LR9 CR0 ;;
kernel_y:
  SET LR10 CR0 ;;
kernel_x:
  MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
  SET LR2 LR13 ; SET LR6 LR12 ; SET LR5 CR0 ;;
  {% if stride == 2 %}ADD LR3 LR12 LR12 ;;{% else %}SET LR3 LR12 ;;{% endif %}
  ADD LR3 LR3 LR10 ;;
  {% if padding %}DEC LR3 {{ padding }} ;;{% endif %}
gather:
  {% if stride == 2 %}ADD LR4 LR2 LR2{% else %}SET LR4 LR2{% endif %} ; BGE.S LR6 {{ cr.odims }}.H gather_done ;;
  ADD LR4 LR4 LR9 ;;
  {% if padding %}DEC LR4 {{ padding }} ; {% endif %}BLT.S LR3 CR0 gather_skip ;;
  BGE.S LR3 {{ cr.idims }}.H gather_skip ;;
  BLT.S LR4 CR0 gather_skip ;;
  ADD LR1 LR14 LR3 ; BGE.S LR4 {{ cr.idims }}.L gather_skip ;;
  LD.MULT R0 LR1 {{ cr.in0 }} ;;
  MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.full }}.H ;;
gather_skip:
  INC LR2 1 ; INC LR5 1 ;;
  BLT.S LR2 {{ cr.odims }}.L gather_y_ok ;;
  SET LR2 CR0 ; INC LR6 1 ; INC LR3 {{ stride }} ;;
gather_y_ok:
  BLT.S LR5 LR15 gather ;;
gather_done:
  ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.staged }} LR7 ;;
  INC LR7 1 ;;
  INC LR10 1 ;;
  BLT.S LR10 {{ cr.kdims }}.H kernel_x ;;
  INC LR9 1 ;;
  BLT.S LR9 {{ cr.kdims }}.L kernel_y ;;
  INC LR8 1 ; ADD LR14 LR14 {{ cr.idims }}.H ;;
  BLT.S LR8 {{ cr.channels }}.L input_channel ;;
  SET LR12 LR6 ; SET LR13 LR2 ; SET LR8 CR0 ;;
  SET LR9 CR0 ; SET LR10 LR11 ;;
output_channel:
  SET LR7 CR0 ; LD.MULT.CYCLIC LR8 {{ cr.weights }} LR0 ;;
  MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.weights }} LR0 ;;
  MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ;;
tap:
  LD.MULT R0 LR7 {{ cr.staged }} ;;
  LD.MULT.CYCLIC LR8 {{ cr.weights }} LR0 ;;
  MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.weights }} LR0 ;;
  MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; INC LR7 1 ;;
  BLT.S LR7 {{ cr.ntaps }} tap ;;
  {% if (out0_d2 * out0_d3) % 128 %}
  SET LR1 CR0 ;;
  {% for n in range(0, (out0_d2 * out0_d3) // 128, 255) %}INC LR1 {{ [255, (out0_d2 * out0_d3) // 128 - n]|min }} ;;{% endfor %}
  BEQ LR11 LR1 partial_store ;;
  {% endif %}
  ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
  {% if (out0_d2 * out0_d3) % 128 %}B stored ;;
partial_store:
  ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
stored:
  {% endif %}
  INC LR9 1 ; ADD LR10 LR10 {{ cr.tiles }} ;;
  BLT.S LR9 {{ cr.channels }}.H output_channel ;;
  INC LR11 1 ;;
  BLT.S LR11 {{ cr.tiles }} tile ;;
  HALT ;;
zero_tile:
  MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR9 CR0 ; SET LR10 LR11 ;;
zero_channel:
  ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
  INC LR9 1 ; ADD LR10 LR10 {{ cr.tiles }} ;;
  BLT.S LR9 {{ cr.channels }}.H zero_channel ;;
  INC LR11 1 ;;
  BLT.S LR11 {{ cr.tiles }} zero_tile ;;
  HALT ;;
