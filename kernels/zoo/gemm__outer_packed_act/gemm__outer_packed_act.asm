{% macro mac(src, op='ACC.ADD') %}MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; {{ op }} ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR3 1 ; DEC LR4 1 ;;
    SET LR12 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
row:
    SET LR11 CR0 ; SET LR13 CR0 ; SET LR2 LR15 ;;
    SET LR1 LR12 ;;
pixel:
    SET LR8 CR0 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
tile:
    SUB LR5 LR2 {{ cr.pitch }} ; SET LR10 CR0 ;;
    {{ mac('CR1', 'ACC.ADD.FIRST') }} ;;
{% if k <= 32 %}
{% for channel in range(k) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.pitch }} ;;
    {{ mac('LR1') }} ;;
    {{ mac('LR1') }} ;;
{% endfor %}
{% else %}
channel:
    LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.pitch }} ; INC LR10 1 ;;
    {{ mac('LR1') }} ;;
    {{ mac('LR1') }} ; BLT.S LR10 {{ cr.k }} channel ;;
{% endif %}
    BLT.S LR6 {{ cr.last }} store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.m_last }} next ;;
    HALT ;;
next:
    INC LR11 1 ; SET LR7 CR0 ;;
    INC LR7 {{ in0_d3 }} ;;
    BLT.S LR11 LR7 col_next ;;
    INC LR14 1 ; SET LR7 CR0 ;;
    INC LR7 {{ in0_d2 }} ;;
    BLT.S LR14 LR7 next_row ;;
    SET LR14 CR0 ; SET LR12 CR0 ;;
    INC LR15 {{ ((in0_d3 + 1) // 2) * ((2 * in0_d2 + 127) // 128) - ((in0_d2 - 1) // 128) }} ; B row ;;
next_row:
    INC LR12 1 ; SET LR7 CR0 ;;
    INC LR7 128 ;;
    BLT.S LR12 LR7 row ;;
    SET LR12 CR0 ; INC LR15 1 ; B row ;;
col_next:
    BLT.S CR0 LR13 even_col ;;
    INC LR13 1 ; INC LR1 {{ in0_d2 % 128 }} ; INC LR2 {{ in0_d2 // 128 }} ;;
    SET LR7 CR0 ;;
    INC LR7 128 ;;
    BLT.S LR1 LR7 pixel ;;
    DEC LR1 128 ; INC LR2 1 ; B pixel ;;
even_col:
    SET LR13 CR0 ; SET LR1 LR12 ;;
    INC LR2 {{ ((2 * in0_d2 + 127) // 128) - (in0_d2 // 128) }} ;;
    SET LR7 LR12 ; SET LR10 CR0 ;;
    INC LR7 {{ in0_d2 % 128 }} ; INC LR10 128 ;;
    BLT.S LR7 LR10 pixel ;;
    DEC LR2 1 ; B pixel ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    INC LR6 1 ; B tile ;;
