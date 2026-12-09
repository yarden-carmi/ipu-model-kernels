{% set packed = act_out0 == 'hardswish' and in0_d3 <= 128 and n % 128 > 0 and n % 128 <= 16 and k % 8 == 0 and k >= 16 %}
{% set single = (act_out0 == 'hardsigmoid' and in0_d3 == 1 and n <= 128) or (act_out0 == 'hardswish' and k == 48 and n == 144 and in0_d3 == 14) %}
{% macro packed_group(final) %}
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; SET LR8 LR13 ; SET LR11 LR13 ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR11 ; INC LR6 1 ; INC LR11 144 ;;
{% for j in range(8) %}
    MULT.RC.VE LR8 LR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 16{% if j == 7 and not final %} ; INC LR7 8 ; INC LR6 1{% endif %} ;;
    MULT.RC.VE LR11 LR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if j != 0 %} ; INC LR11 16{% endif %}{% if j != 7 or not final %} ; ADD LR4 LR4 {{ cr.pitch }} ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %}{% if j == 7 %}{% if final %} ; B clamp{% else %} ; BLT.S LR7 LR9 packed_loop{% endif %}{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR14 CR0 ; DEC LR9 1 ; DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
{% if packed %}
    SET LR13 CR0 ;;
    DEC LR13 16 ;;
{% endif %}
plane:
    SET LR1 CR0 ; SET LR12 CR0 ;;
pixel:
    SET LR5 CR0 ; SET LR6 CR0 ;;
tile:
    LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ; SET LR4 LR2 ; SET LR7 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.in0 }}{% if packed %} ; INC LR5 1{% endif %} ;;
{% if packed %}
    BEQ LR5 {{ cr.bt }} packed_start ;;
{% endif %}
tap:
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
{% if single %}
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.in0 }} ; ADD LR4 LR4 {{ cr.pitch }} ; INC LR6 2 ; INC LR7 1 ; BLT.S LR7 LR9 tap ;;
{% else %}
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.in0 }} ; ADD LR4 LR4 {{ cr.pitch }} ; INC LR6 1 ; INC LR7 1 ; BLT.S LR7 LR9 tap ;;
{% endif %}
{% if act_out0 == 'hardswish' %}
{% if packed %}
clamp:
{% endif %}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
{% else %}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.neg }} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
{% endif %}
{% if not packed %}
    INC LR5 1 ;;
{% endif %}
    BEQ LR5 {{ cr.bt }} last ;;
    ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B tile ;;
last:
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR1 1 ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.in0_d3 }} next_pixel ;;
    ADD LR14 LR14 LR10 ; DEC LR15 1 ;;
    SET LR2 LR14 ; BNE LR15 CR0 plane ;;
    HALT ;;
next_pixel:
    {% if in0_d3 > 128 %}
    SET LR13 CR0 ; INC LR13 128 ; BNE LR1 LR13 pixel ;;
    SET LR1 CR0 ; INC LR2 1 ;;
    {% endif %}
    B pixel ;;
{% if packed %}
packed_start:
    INC LR7 8 ;;
packed_loop:
    {{ packed_group(false) }}
    {{ packed_group(true) }}
{% endif %}
