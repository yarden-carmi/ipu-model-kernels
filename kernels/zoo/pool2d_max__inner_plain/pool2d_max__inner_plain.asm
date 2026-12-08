{% set tiles = (in0_d3 + 127) // 128 %}
{% set pack = 2 if out0_d3 <= 64 else 1 %}
{% macro pixels(label, count, trips) %}
    SET LR9 CR0 ; SET LR7 CR0 ;;
    INC LR9 127 ;;
{% if trips > 32 %}
{{ label }}:
{% endif %}
{% for x in range(trips if trips <= 32 else 1) %}
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ; DEC LR9 127 ; INC LR6 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 127 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 {% if trips > 32 %}; INC LR7 1 ; BLT.S LR7 {{ count }} {{ label }}{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR1 1 ; DEC LR3 1 ; SET LR13 CR0 ;;
channel:
    SET LR15 CR0 ;;
row:
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% for p in range(pack) %}
{% if p %}
    BGE.S LR15 {{ cr.outheight }} store_tail ;;
{% endif %}
{% for t in range(tiles) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
    LD.MULT R1 LR1 {{ cr.in0 }} ; INC LR1 {{ tiles }} ;;
    {{ pixels('pixels_' ~ p ~ '_' ~ t, cr.firstlast if t == 0 and tiles == 2 else cr.secondlast if tiles == 2 else cr.outlast, 64 if t == 0 and tiles == 2 else out0_d3 - 64 if tiles == 2 else out0_d3) }}
    {% if tiles == 2 and t == 0 %}DEC LR1 2 ;;{% endif %}
{% endfor %}
    INC LR15 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; BLT.S LR15 {{ cr.outheight }} row ;;
    INC LR13 1 ; BLT.S LR13 {{ cr.totalchannels }} channel ;;
    HALT ;;
{% if pack == 2 %}
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tailds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    INC LR13 1 ; BLT.S LR13 {{ cr.totalchannels }} channel ;;
    HALT ;;
{% endif %}
