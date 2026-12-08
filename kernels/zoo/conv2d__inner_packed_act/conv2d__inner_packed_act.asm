{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set qp = cr.full ~ '.H' %}
{% set ow = out0_d3 %}
{% set odd = ((in0_d3 + 7) // 16) * 16 %}
{% set skew = in0_d3 - odd %}
{% set split = 128 // ow %}

{# LR6 names the previous shifted row; LR13 names the current one. #}
{% macro shift(mask, load) %}
    MULT.RC.VE LR12 CR1 0 {{ mask }} {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ cr.shifted }} LR13 {{ load }} ;;
{% endmacro %}

{% macro taps(base, delta) %}
    {% for dx in [-1, 0, 1] %}
    MULT.RC.VE LR12 LR4 0 {{ 'LR2' if dx < 0 else 'LR0' }} {{ ds }} {{ qi }} ; ACC.ADD ; INC LR4 1 ; {{ ('ADD LR12 ' ~ base ~ ' ' ~ cr.width ~ '.H' if delta else 'SUB LR12 LR0 CR1') if loop.first else 'INC LR12 1' }} ;;
    MULT.RC.VE LR12 LR9 0 {{ 'LR2' if dx < 0 else 'LR0' }} {{ ds }} {{ qi }} ; ACC.ADD ; INC LR9 1 ;;
    {% endfor %}
{% endmacro %}

{# Gather even x straight into the declared 9-row tile. The two output
   halves can split an image row; their intersection sets the byte lists. #}
{% macro pack(rows, tag) %}
    {% for half in range(2) %}
    MULT.EE LR0 CR0 0 LR0 {{ ds }} {{ qo }} ; ACC.ADD.FIRST ; SET LR9 LR5 ;;
    {% for y in range(rows) %}
    {% set start = [y*ow, half*128]|max %}
    {% set stop = [(y+1)*ow, (half+1)*128]|min %}
    {% if start < stop %}
    LD.MULT.CYCLIC LR9 {{ cr.pixels }} LR0 ; SET LR2 {{ cr.src }} ; SET LR3 LR10 ; SET LR12 {{ cr.dst }} ;;
    SET LR13 LR11 ;;
    {% set p = namespace(s=0, d=0) %}
    {% for pos in range(start, stop, 8) %}
    {% set m = 8 - [8, stop-pos]|min %}
    {% set s = 2*(pos-y*ow-m) %}
    {% set d = pos-half*128-m %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qp if y == split else qo }} ; ACC.RESHAPE LRD2 LRD12 {{ m }} {% if s != p.s %}; ADDBI LRD2 {{ s-p.s }}{% endif %} {% if d != p.d %}; ADDBI LRD12 {{ d-p.d }}{% endif %} ;;
    {% set p.s = s %}{% set p.d = d %}
    {% endfor %}
    {% endif %}
    {% if not loop.last %}INC LR9 1 ;;{% endif %}
    {% endfor %}
    {% set outds = (cr.last ~ ('.H' if half else '.L')) if tag == 'tail' else (cr.tail ~ '.L' if half else ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ outds }} {{ qo }} {{ cr.out0 }} LR14 ; INC LR14 1 ;;
    {% endfor %}
{% endmacro %}

    SET LR7 CR0 ; SET LR8 CR0 ; SET LR14 CR0 ;;
    DEC LR8 1 ; DEC LR14 1 ;;
channel:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR1 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR5 128 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR10 255 ; INC LR11 255 ; SET LR6 CR0 ;;
    INC LR10 1 ; INC LR11 129 ; SET LR15 CR0 ;;
    INC LR15 {{ out0_d2 - 1 }} ; LD.MULT R0 LR8 {{ cr.weights }} ; INC LR8 1 ;;
    INC LR8 1 ; LD.MULT R1 LR8 {{ cr.weights }} ;;
    MULT.EE LR0 CR0 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ cr.shifted }} LR6 ;;
    SET LR1 CR0 ;;
    INC LR1 {{ split }} ;;
row:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; ADD LR13 LR6 CR1 ; SET LR12 CR0 ;;
    {% if skew == 0 %}
    {{ shift('LR0','; LD.MULT.CYCLIC LR6 ' ~ cr.shifted ~ ' LR10') }}
    {% else %}
    {% for k in range(0, skew|abs, 3) %}
    {% set d = [3, (skew|abs)-k]|min * (1 if skew > 0 else -1) %}
    {% set slot = 0 if loop.first else 128 %}
    SET LR3 CR0 ; SET LR12 CR0 {% if not loop.first %}; LD.MULT.CYCLIC LR13 {{ cr.shifted }} LR5{% endif %} ;;
    {{ 'DEC' if slot+d < 0 else 'INC' }} LR12 {{ (slot+d)|abs }} ; {{ 'DEC' if d > 0 else 'INC' }} LR3 {{ d|abs }} ;;
    {{ shift('LR3', '; LD.MULT.CYCLIC LR6 ' ~ cr.shifted ~ ' LR10' if loop.last else '') }}
    {% endfor %}
    {% endif %}
    LD.MULT.CYCLIC LR13 {{ cr.shifted }} LR11 ; SET LR9 LR5 ; SET LR4 LR0 ;;
    MULT.EE LR4 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.EE LR9 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ;;
    {{ taps('LR10',odd) }}
    {{ taps('LR0',0) }}
    {{ taps('LR11',odd) }}
    BEQ LR6 LR1 split_pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.width }}.L {{ qo }} {{ cr.pixels }} LR6 ; B next_pixel ;;
split_pixel:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.width }}.L {{ qp }} {{ cr.pixels }} LR6 ; INC LR1 9 ;;
next_pixel:
    INC LR6 1 ; INC LR7 1 ; BLT.S LR6 LR15 row ;;

    SET LR5 CR0 ; SET LR10 {{ cr.src }} ; SET LR11 {{ cr.dst }} ;;
    ADD LR11 LR11 {{ cr.byte4 }} ; ADD LR10 LR10 {{ cr.byte4 }} ;;
    ADD LR10 LR10 {{ cr.byte4 }} ; SET LR15 CR0 ;;
    {% if out0_d2 >= 9 %}
    INC LR15 {{ (out0_d2 // 9 - 1) * 9 }} ;;
pack_group:
    {{ pack(9,'full') }}
    INC LR5 9 ; BLT.S LR5 LR15 pack_group ;;
    {% endif %}
    {% if out0_d2 % 9 %}{{ pack(out0_d2 % 9,'tail') }}{% endif %}
    SET LR15 CR0 ;;
    {% for step in range(0,2*cout-1,255) %}INC LR15 {{ [255,2*cout-1-step]|min }} ;;{% endfor %}
    BLT.S LR8 LR15 channel ;;
    HALT ;;
