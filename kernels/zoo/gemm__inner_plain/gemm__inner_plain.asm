{% set ds = cr.full ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR7 CR0 ;;
    SET LR12 {{ cr.channels }} ; SET LR0 CR0 ;;
channel:
    SET LR15 {{ cr.pitch }} ; SET LR2 CR0 ;;
tile:
    SET LR8 CR0 ; SET LR3 CR0 ;;
    INC LR3 128 ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
row:
    SET LR4 LR2 ; SET LR5 LR11 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
{% for c in range((s0_k + 127) // 128) %}
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;{% if not loop.last %} INC LR4 1 ;{% endif %};
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{{ '.FIRST' if loop.first else '' }} LR8 {{ ds }} ; INC LR5 1{% if not loop.last %} ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
    INC LR4 1 ; DEC LR15 1 ; INC LR8 1 ;;
    SET LR2 LR4 ;;
    BEQ LR15 CR0 activate ;;
    BLT.S LR8 LR3 row ;;
activate:
    LD.MULT R0 LR7 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    LD.MULT R0 LR10 {{ cr.c }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD ;;
    BEQ LR15 CR0 last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; B tile ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; INC LR7 1 ; DEC LR12 1 ;;
{% for c in range((s0_k + 127) // 128) %}
    INC LR11 1 ;;
{% endfor %}
    BLT.S CR0 LR12 channel ;;
    HALT ;;
