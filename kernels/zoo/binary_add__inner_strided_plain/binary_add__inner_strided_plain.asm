{% set step = 8 if in0_d2 % 8 == 0 and (out0_d0 * out0_d1) % 8 == 0 and (128 // out0_d0) * out0_d0 % 8 == 0 else 1 %}
    INC LR13 128 ;;
{% if step == 8 %}
    SET LR0 {{ cr.seed0 }} ; SET LR1 {{ cr.seed1 }} ;;
{% endif %}
row:
{% if step == 8 %}
    SET LR2 {{ cr.seed0 }} ; SET LR3 {{ cr.seed1 }} ; SET LR6 CR0 ;;
{% else %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;;
{% endif %}
    SET LR11 LR12 ;;
    INC LR11 1 ;;
    BEQ LR11 {{ cr.width }} last_width ;;
    SET LR10 LR13 ; B element ;;
last_width:
    SET LR10 {{ cr.valid }} ;;
element:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.VE LR7 CR1 0 LR7 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 {{ 0 if step == 8 else 7 }} ;;
    ADDBI LRD0 {{ step }} ; ADDBI LRD2 {{ step }} ; INC LR5 {{ step }} ;;
    INC LR14 {{ step }} ; INC LR6 {{ step }} ;;
    BEQ LR14 {{ cr.input_width }} input_end ;;
    BEQ LR5 LR13 input_next ;;
    B check_element ;;
input_end:
    SET LR14 CR0 ;;
input_next:
{% if step == 8 %}
    SET LR0 {{ cr.seed0 }} ; SET LR1 {{ cr.seed1 }} ; SET LR5 CR0 ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
{% endif %}
    INC LR4 1 ;;
check_element:
    BLT.S LR6 LR10 element ;;
    LD.MULT R1 LR8 {{ cr.in1 }} ;;
    MULT.VE LR13 CR1 0 LR7 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; BEQ LR11 {{ cr.width }} store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; B advance ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
advance:
    INC LR8 1 ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.width }} next_row ;;
    SET LR12 CR0 ;;
next_row:
    BLT.S LR8 {{ cr.rows }} row ;;
    HALT ;;
