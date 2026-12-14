{# Gather the even output columns from the lane-3 input.  The view's
   flattened row for pixel p and channel c is p * in2_d1 + c. #}
    SET LR7 CR0 ; SET LR8 CR0 ;;
channel:
    SET LR4 CR0 ;;
column:
    SET LR2 LR8 ; SET LR5 {{ cr.minus_one }} ; SET LR15 LR12 ; LD.MULT R0 LR8 {{ cr.in2 }} ;;
    DEC LR15 2 ;;
{% if in2_d2 > 1 %}
pixel:
    MULT.EE LR4 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in2 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; INC LR5 1 ; ADD LR2 LR2 LR14 ; LD.MULT R0 LR2 {{ cr.in2 }} ; BLT.S LR5 LR15 pixel ;;
{% endif %}
    MULT.EE LR4 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in2 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; INC LR5 1 ;;
    SET LR6 LR7 ;;
{% for copy in range(out0_d1 // in2_d1) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    ADD LR6 LR6 LR10 ;;
{% endfor %}
    INC LR7 2 ; INC LR4 1 ; BLT.S LR4 LR11 column ;;
    ADD LR7 LR7 LR10 ;;
    ADD LR7 LR7 LR10 ; INC LR8 1 ; BLT.S LR8 LR13 channel ;;
{# The odd columns are the sum, viewed a second time.  Break the
   source walk at each physical row boundary; within a segment its lane
   index advances by three. #}
{% for c in range(in2_d1) %}
    SET LR4 CR0 ; SET LR7 CR1 ;;
{% for offset in range(c * 3) %}
    ADD LR7 LR7 LR10 ;;
{% endfor %}
odd_column_{{ c }}:
{% for block in range(16) %}
{% for sub in range(8) %}
{% set p = block * 8 + sub %}
{% set x = 3 * p + c %}
{% set y = x %}
{% set prevx = 3 * (p - 1) + c %}
{% set prevy = prevx %}
{% if p == 0 or y // 128 != prevy // 128 or x // 128 != prevx // 128 %}
{% set ns = namespace(end=128) %}
{% for k in range(1, 129 - p) %}
{% set z = 3 * (p + k) + c %}
{% set zz = z %}
{% if ns.end == 128 and (z // 128 != x // 128 or zz // 128 != y // 128) %}{% set ns.end = p + k %}{% endif %}
{% endfor %}
    SET LR2 LR4 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    INC LR2 {{ (y // 128) * in0_d3 }} ; INC LR3 {{ y % 128 }} ; INC LR5 {{ p }} ;;
    SET LR15 CR0 ;;
    INC LR15 {{ ns.end - 1 }} ;;
odd_pixel_{{ c }}_{{ p }}:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR5 {{ cr.one }}.L ;;
    INC LR3 3 ; INC LR5 1 ; BLT.S LR5 LR15 odd_pixel_{{ c }}_{{ p }} ;;
{% endif %}
{% endfor %}
{% endfor %}
    SET LR6 LR7 ;;
{% for copy in range(out0_d1 // in2_d1) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    ADD LR6 LR6 LR10 ;;
{% endfor %}
    INC LR7 2 ; INC LR4 1 ; BLT.S LR4 LR11 odd_column_{{ c }} ;;
{% endfor %}
    HALT ;;
