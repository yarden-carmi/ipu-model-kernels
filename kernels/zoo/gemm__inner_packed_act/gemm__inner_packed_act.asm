{% macro mac(src, op='ACC.ADD') %}MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; {{ op }} ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR3 1 ; DEC LR4 1 ;;
    SET LR15 {{ cr.group }} ; SET LR13 CR0 ;;
    INC LR13 128 ;;
row:
    SET LR7 {{ cr.m_last }} ; SET LR1 CR0 ;;
    SUB LR7 LR7 LR4 ;;
    BLT.S LR7 LR15 tail ;;
    SET LR7 LR15 ;;
tail:
    BLT.S LR7 LR13 bounded ;;
    SET LR7 LR13 ;;
bounded:
    DEC LR7 1 ;;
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
{% if k <= 16 and channel < 10 %}
    {{ mac('LR1') }} ;;
{% endif %}
{% endfor %}
{% else %}
channel:
    LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.pitch }} ; INC LR10 1 ;;
    {{ mac('LR1') }} ; BLT.S LR10 {{ cr.k }} channel ;;
{% endif %}
    BLT.S LR6 {{ cr.last }} store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    INC LR4 1 ; INC LR1 1 ; BLT.S LR1 LR7 pixel ;;
    INC LR2 1 ; SUB LR15 LR15 LR13 ; BLT.S LR4 {{ cr.m_last }} next ;;
    HALT ;;
next:
    BLT.S CR0 LR15 row ;;
    SET LR15 {{ cr.group }} ; B row ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    INC LR6 1 ; B tile ;;
