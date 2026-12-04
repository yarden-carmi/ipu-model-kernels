    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
row:
    SET LR6 CR0 ; SET LR7 LR2 ; SET LR5 CR0 ;;
normalize_start:
    BLT.S LR7 {{ cr.in0_d2 }} chunk ;;
    SUB LR7 LR7 {{ cr.in0_d2 }} ; INC LR6 {{ (in0_d2 + 127) // 128 }} ; B normalize_start ;;
chunk:
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR14 CR0 ;;
    SET LR12 LR15 ; BNE LR5 {{ cr.last_chunk }} element ;;
    SET LR12 {{ cr.length }} ;;
element:
    SET LR8 LR6 ; SET LR9 LR7 ;;
    BLT.S LR9 LR15 load ;;
    INC LR8 1 ; DEC LR9 128 ;;
load:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD10 7 ; INC LR14 1 ; ADD LR7 LR7 {{ cr.stride }} ;;
    ADDBI LRD10 1 ;;
normalize_next:
{% if (out0_d0 * out0_d1 + in0_d2 - 1) // in0_d2 <= 32 %}
{% for n in range((out0_d0 * out0_d1 + in0_d2 - 1) // in0_d2) %}
    BLT.S LR7 {{ cr.in0_d2 }} next_element ;;
    SUB LR7 LR7 {{ cr.in0_d2 }} ; INC LR6 {{ (in0_d2 + 127) // 128 }} ;;
{% endfor %}
{% else %}
    BLT.S LR7 {{ cr.in0_d2 }} next_element ;;
    SUB LR7 LR7 {{ cr.in0_d2 }} ; INC LR6 {{ (in0_d2 + 127) // 128 }} ; B normalize_next ;;
{% endif %}
next_element:
    BLT.S LR14 LR12 element ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    BEQ LR5 {{ cr.last_chunk }} store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR5 1 ; B chunk ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR4 1 ; ADD LR2 LR2 {{ cr.out0_d0 }} ;;
    BLT.S LR4 {{ cr.out0_d1 }} row ;;
    SET LR4 CR0 ; INC LR3 1 ;;
    SET LR2 LR3 ;;
    BLT.S LR3 {{ cr.out0_d0 }} row ;;
    HALT ;;
