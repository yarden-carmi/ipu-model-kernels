{% set ds = cr.full ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ;;
pixel:
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
tile:
    SET LR10 LR7 ;;
    LD.MULT R0 LR10 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; SET LR11 LR2 ; SET LR12 CR0 ;;
tap:
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR8 1 ; ADD LR11 LR11 {{ cr.pitch }} ; INC LR12 1 ; BLT.S LR12 LR13 tap ;;
{% if act_out0 == 'hardsigmoid' %}
    SET LR10 CR0 ;;
    INC LR10 1 ; LD.MULT R0 LR10 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ iq }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.sixth }} 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
{% elif act_out0 == 'silu' %}
    SET LR10 CR0 ;;
    INC LR10 2 ;;
    LD.MULT R0 LR10 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.neg }} ;;
    SET LR4 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR4 ;;
{% for i in range(3) %}
    INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR4 ;;
{% endfor %}
    INC LR10 1 ; LD.MULT R0 LR10 {{ cr.neg }} ; SET LR4 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR0 ;;
{% for i in range(4) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} ;;
    {% if not loop.last %}INC LR4 1 ;; LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR0 ;;{% endif %}
{% endfor %}
{% endif %}
    INC LR9 1 ;;
    BEQ LR9 {{ cr.plane_stride }} last_tile ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR7 3 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ oq }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    INC LR5 1 ;;
    BEQ LR5 LR14 done ;;
    INC LR1 1 ; INC LR2 {{ (in0_d2 + 127) // 128 }} ;
    SET LR10 CR0 ;;
{% for i in range(0, in0_d3, 255) %}    INC LR10 {{ [255, in0_d3-i] | min }} ;; {% endfor %}
    BLT.S LR1 LR10 pixel ;;
    SET LR1 CR0 ; SET LR2 CR0 ; INC LR6 1 ;;
    SET LR10 CR0 ;;
{% for i in range(0, in0_d2, 255) %}    INC LR10 {{ [255, in0_d2-i] | min }} ;; {% endfor %}
    BLT.S LR6 LR10 pixel ;;
    SET LR6 CR0 ; B pixel ;;
done:
    HALT ;;
