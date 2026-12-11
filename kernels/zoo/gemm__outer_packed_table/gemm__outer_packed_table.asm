{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set pack = 128 // in0_d1 %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR0 1 ; SET LR9 CR0 ; SET LR11 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
    SET LR12 CR0 ;;
pixel:
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR15 LR13 ;;
tile:
    {# Broadcast one input channel from the selected packed pixel onto the output-channel lanes. #}
    LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ; SET LR8 LR12 ; SET LR7 {{ cr.k }} ;;
{% for i in range(3) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} ; INC LR5 1 ; LD.MULT.CYCLIC {{ 'LR5 ' ~ cr.b if i < 2 else 'LR6 ' ~ cr.w }} LR0 ;;
{% endfor %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR8 1 ;;
tap:
    {# LR6 points at the current weight row; the final prefetch is covered by fold's guard row. #}
    MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ; DEC LR7 1 ; INC LR8 1 ; BLT.S CR1 LR7 tap ;;
{% if act_out0 == 'silu' %}
    SET LR1 CR0 ; SET LR4 CR0 ;;
    INC LR4 9 ;;
    LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
{% for i in range(3) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
{% endfor %}
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
{% for i in range(4) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if i < 3 %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 {% endif %};;
{% endfor %}
{% elif act_out0 == 'hardswish' %}
    {# Clamp negative overshoot, then average the LUT at two centered sub-bin offsets. #}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    SET LR4 CR0 ; SET LR1 CR0 ;; INC LR4 5 ;; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; DEC LR4 4 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ iq }} {{ cr.tmp }} LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ iq }} {{ cr.tmp }} LR1 ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    SET LR1 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
{% for i in range(2) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if i == 0 %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 {% endif %};;
{% endfor %}
{% elif act_out0 != 'silu' %}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE relu6 {{ ds }} {{ iq }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.neg }} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
{% endif %}
{% set fn = 'identity' if act_out0 in ['hardswish', 'silu'] else 'generic' %}
{% macro store(fn, width, dst=cr.out0, ptr='LR3') %}
    ACTIVATE.QUANTIZE {{ fn }} {{ width }} {{ oq }} {{ dst }} {{ ptr }} ;;
{% endmacro %}
{% if n > 128 and n % 128 %}
    BEQ LR15 CR1 tail_chunk ;;
    {{ store(fn, ds) }}
    B advance ;;
tail_chunk:
    {{ store(fn, cr.tail ~ '.L') }}
advance:
{% else %}
    {{ store(fn, cr.tail ~ '.L' if n % 128 else ds) }}
{% endif %}
    INC LR3 1 ; DEC LR15 1 ; BLT.S CR1 LR15 tile ;;
    INC LR9 1 ; INC LR11 1 ;;
    BEQ LR9 {{ cr.m }} done ;;
{% if pack > 1 %}
    INC LR12 {{ in0_d1 }} ;;
    BEQ LR11 {{ cr.in0_d3 }} row_end ;;
    SET LR14 CR0 ;; INC LR14 {{ pack * in0_d1 }} ;;
    BLT.S LR12 LR14 pixel ;;
    SET LR12 CR0 ; INC LR2 1 ; B pixel ;;
row_end:
    SET LR12 CR0 ;;
{% else %}
    BNE LR11 {{ cr.in0_d3 }} next_input ;;
{% endif %}
    SET LR11 CR0 ;;
next_input:
    INC LR2 1 ; B pixel ;;
done:
    HALT ;;
