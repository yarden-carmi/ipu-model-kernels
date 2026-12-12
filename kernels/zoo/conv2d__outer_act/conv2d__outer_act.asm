{% set q = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set digits = 3 if cout <= 32 else 1 %}
{% set pipeline = stride == 2 and digits == 1 and out0_d3 > 2 %}
{% macro sample(y, dx) %}
    {% if dx %}ADD LR3 LR{{11+y}} CR1 ; INC LR{{11+y}} 2{% else %}SET LR3 LR{{11+y}}{% endif %} ; LD.MULT.CYCLIC LR3 {{cr.in0}} {{['LR0','LR7','LR8'][y]}}
{% endmacro %}
{% macro product(y, ra='R0', first=false) %}
    MULT.RC.VV {{['LR0','LR7','LR8'][y]}} {{ra}} 0 LR0 {{ds}} {{q}} ; ACC.ADD{% if first %}.FIRST{% endif %}
{% endmacro %}
{% macro weight(step) %}
    {% if step %}{{'INC' if step > 0 else 'DEC'}} LR4 {{step|abs}} ; {% endif %}LD.MULT R0 LR4 {{cr.weights}}
{% endmacro %}
{# The left pixels are resident. Consume each before replacing it, and
   dedicate R1 to the middle-right coefficient to expose a pixel load slot. #}
{% macro pipelined_pixel(label) %}
    {{product(0, first=true)}} ; {{weight(3)}} ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; {{sample(0,0)}} ;;
    {{product(0)}} ; {{weight(-2)}} ;;
    {{product(1)}} ; {{weight(3)}} ;;
    {{sample(1,0)}} ;;
    {{product(1)}} ; {{weight(-2)}} ;;
    {{product(2)}} ; {{weight(3)}} ;;
    {{sample(2,0)}} ;;
    {{product(2)}} ; {{weight(1)}} ;;
    {{sample(0,1)}} ;;
    {{product(0)}} ; {{sample(1,1)}} ;;
    {{product(1,'R1')}} ; {{weight(2)}} ;;
    {{sample(2,1)}} ;;
    {{product(2)}} ; SET LR4 CR1 ; {{weight(0)}} ; ACTIVATE.QUANTIZE {{act_out0}} {{cr.dw_tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR5 1 ; BLT.S LR5 LR14 {{label}} ;;
{% endmacro %}
{# Each cyclic slot holds one input pixel across channels. Keep the right
   column for the next output's left (stride 2) or center (stride 1). #}
{% macro pixel(ys, xs, reuse, loop_label=none) %}
{% set taps = [] %}
{% for x in xs %}{% for y in ys %}{% set _ = taps.append((x,y)) %}{% endfor %}{% endfor %}
{% set first = 1 + taps[0][0]*3 + taps[0][1] %}
    SET LR4 {{ {1:'CR1', 2:cr.two, 4:cr.four, 5:cr.five}[first] }} ; MULT.VE LR7 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST {% if digits == 1 %}; LD.MULT R0 LR4 {{cr.weights}} {% else %}; SET LR3 {{cr.ten}} ; LD.MULT R0 LR3 {{cr.weights}} {% endif %} ;;
{% if digits == 3 %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; SET LR3 {{cr.twenty}} ; LD.MULT R0 LR3 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; LD.MULT R0 LR4 {{cr.weights}} ;;
{% endif %}
{% for x,y in taps %}
{% set last_tap = loop.last %}
{% set delta = 0 if last_tap else 3*(taps[loop.index][0]-x)+taps[loop.index][1]-y %}
{% set cached = reuse and x == (0 if stride == 2 else 1) %}
{% set slot = 'LR10' if stride == 1 and x == 0 else ['LR0','LR7','LR8'][y] %}
{% if not cached %}
    {% if x == 0 %}SUB LR3 LR{{11+y}} CR1 {% elif x == 2 %}ADD LR3 LR{{11+y}} CR1 ; INC LR{{11+y}} {{stride}} {% else %}SET LR3 LR{{11+y}} {% endif %}; LD.MULT.CYCLIC LR3 {{cr.in0}} {{slot}} ;;
{% endif %}
{% for d in range(digits) %}
    MULT.RC.VV {{slot}} R0 0 LR0 {{ds}} {{q}} ; ACC.ADD
{% if not loop.last %}
    ; INC LR4 10 ; LD.MULT R0 LR4 {{cr.weights}}
{% elif not last_tap %}
    ; {{ 'DEC' if digits == 3 else 'INC' }} LR4 {{ 20-delta if digits == 3 else delta }} ; LD.MULT R0 LR4 {{cr.weights}}
{% else %}
    ; ACTIVATE.QUANTIZE {{act_out0}} {{cr.dw_tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR5 1 {% if loop_label %}; BLT.S LR5 LR14 {{loop_label}} {% endif %}
{% endif %} ;;
{% endfor %}
{% endfor %}
{% endmacro %}

{% macro scan(tag, ys) %}
    SET LR5 CR0 ; SUB LR11 LR1 {{cr.dw_pitch}} ; SET LR12 LR1 ;;
    ADD LR13 LR1 {{cr.dw_pitch}} ;;
    {{ pixel(ys, [1,2] if in0_d3 > 1 else [1], false) }}
{% set right_full = (out0_d3-1)*stride+1 < in0_d3 %}
{% if out0_d3 > 2 %}
{% if pipeline and ys|length == 3 %}
    SET LR4 CR1 ; {{weight(0)}} ; SET LR3 CR1 ;;
    INC LR3 7 ; LD.MULT R1 LR3 {{cr.weights}} ;;
    x_{{tag}}:
    {{ pipelined_pixel('x_' ~ tag) }}
    LD.MULT R1 LR0 {{cr.weights}} ;;
{% else %}
    x_{{tag}}:
    {{ pixel(ys, [0,1,2], true, 'x_' ~ tag) }}
{% endif %}
{% endif %}
{% if out0_d3 > 1 %}
    {{ pixel(ys, [0,1,2] if right_full else [0,1], true) }}
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR7 128 ; INC LR8 128 ; SET LR10 CR0 ;;
    INC LR8 128 ; INC LR10 192 ; LD.MULT R1 LR0 {{cr.weights}} ;;
     ADD LR10 LR10 LR10 ; DEC LR2 1 ;;
{% if pipeline %}
     LD.MULT.CYCLIC LR0 {{cr.weights}} LR10 ;;
{% endif %}
    {{ scan('top', [1,2] if in0_d2 > 1 else [1]) }}
{% set bottom_full = (out0_d2-1)*stride+1 < in0_d2 %}
{% if out0_d2 > 1 %}
{% for i in range(stride) %}    ADD LR1 LR1 {{cr.dw_pitch}} ;;{% endfor %}
{% endif %}
{% if out0_d2 > 2 %}
    INC LR6 1 ;;
    middle_y:
    {{ scan('mid', [0,1,2]) }}
{% for i in range(stride) %}    ADD LR1 LR1 {{cr.dw_pitch}} ;;{% endfor %}
    INC LR6 1 ;;
    BLT.S LR6 LR15 middle_y ;;
{% endif %}
{% if out0_d2 > 1 %}
    {{ scan('bottom', [0,1,2] if bottom_full else [0,1]) }}
{% endif %}
    HALT ;;
