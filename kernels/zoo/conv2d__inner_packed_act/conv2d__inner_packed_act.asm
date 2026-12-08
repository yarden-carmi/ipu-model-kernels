{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set unroll_y = kh <= 3 %}
{% set reuse_x = kw == 3 and kh <= 3 and padding == 1 and stride == 1 and in0_d3 >= 16 and 128 % in0_d3 == 0 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}

{# Convert a bounded offset from the current plane row to a row and lane.
   Forward branches keep the carry handling out of the channel loop. #}
{% macro split_row(lane, row, limit, tag) %}
    SET LR0 CR0 ;; INC LR0 128 ;;
{% for i in range(limit // 128) %}
    BLT.S {{ lane }} LR0 split_done_{{ tag }} ;;
    DEC {{ lane }} 128 ; INC {{ row }} 1 ;;
{% endfor %}
split_done_{{ tag }}:
    SET LR0 CR0 ;;
{% endmacro %}

{% macro tap(tag, ky) %}
    BLT.S LR7 CR0 skip_{{tag}} ;;
    BGE.S LR7 {{ cr.v10 }} skip_{{tag}} ;;
    ADD LR15 LR4 LR7 ; SET LR9 LR10 ; SET LR8 CR0 ;;
    {{ split_row('LR15', 'LR9', [127 + (ky + 1 if unroll_y else kh) * in0_d3 - 1, in0_d2 * in0_d3 - 1] | min, tag) }}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
{% if cin > 4 %}ic_{{tag}}:{% endif %}
{% for c in range(cin if cin <= 4 else 1) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ; ADD LR9 LR9 {{ cr.stepc }} ;;
    MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 {% if cin > 4 %}; INC LR8 1 ; BLT.S LR8 {{ cr.v13 }}.L ic_{{tag}}{% endif %} ;;
{% endfor %}
    B tap_end_{{tag}} ;;
skip_{{tag}}:
    ADD LR5 LR5 {{ cr.v13 }}.H ;;
tap_end_{{tag}}:
{% endmacro %}

{# For widths dividing a packed row, all valid horizontal taps for this
   channel are scalars in the same activation row. #}
{% macro horizontal(tag, ky, first, count) %}
    ADD LR15 LR4 LR3 ; SET LR9 LR10 ; SET LR8 CR0 ;;
{% if first %}    INC LR15 {{ first }} ; INC LR5 {{ 2 * first }} ;;{% endif %}
    {{ split_row('LR15', 'LR9', [127 + (ky + 1) * in0_d3 - 1, in0_d2 * in0_d3 - 1] | min, tag) }}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; SET LR7 LR15 ;;
ic_{{tag}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR15 LR7 ;;
{% for k in range(count) %}
    MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 {% if k %}; INC LR15 1 {% endif %};;
    MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 {{ 1 + (2 * (3 - count) if loop.last else 0) }} {% if loop.last %}; ADD LR9 LR9 {{ cr.stepc }} ; INC LR8 1 ; BLT.S LR8 {{ cr.v13 }}.L ic_{{tag}} {% endif %};;
{% endfor %}
{% if first %}    DEC LR5 {{ 2 * first }} ;;{% endif %}
{% endmacro %}

{% macro block(b) %}
    SET LR14 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    SET LR6 LR2 ; SET LR4 LR12 ; SET LR11 CR0 ;;
{% for ky in range(kh if unroll_y else 1) %}
{% set yt = b ~ '_' ~ ky %}
{% if not unroll_y %}ky_{{b}}:{% endif %}
    BLT.S LR6 CR0 skip_y_{{yt}} ;;
    BGE.S LR6 {{ cr.v9 }} skip_y_{{yt}} ;;
{% if reuse_x %}
    BLT.S LR3 CR0 left_{{yt}} ;;
    SET LR7 LR3 ;; INC LR7 2 ;;
    BGE.S LR7 {{ cr.v10 }} right_{{yt}} ;;
    {{ horizontal(yt ~ '_middle', ky, 0, 3) }}
    B next_y_{{yt}} ;;
left_{{yt}}:
    {{ horizontal(yt ~ '_left', ky, 1, 2) }}
    B next_y_{{yt}} ;;
right_{{yt}}:
    {{ horizontal(yt ~ '_right', ky, 0, 2) }}
{% else %}
    SET LR7 LR3 ;;
{% for kx in range(kw) %}
    {{ tap(yt ~ '_' ~ kx, ky) }}
{% if not loop.last %}    INC LR7 1 ;;{% endif %}
{% endfor %}
{% endif %}
    B next_y_{{yt}} ;;
skip_y_{{yt}}:
    ADD LR5 LR5 {{ cr.offsets }} ;;
next_y_{{yt}}:
{% if not unroll_y or not loop.last %}
    INC LR6 1 ; INC LR11 1 ; {{ offset('LR4', in0_d3) }}
{% endif %}
{% if not unroll_y %}
    BLT.S LR11 {{ cr.v11 }} ky_{{b}} ;;
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ; SET LR10 CR0 ; SET LR3 CR0 ;;
    {{ offset('LR2', -padding) }}
    {{ offset('LR12', -padding * in0_d3) }}
    {{ offset('LR3', -padding) }}
{# A single pixel backedge avoids nesting variable row-wrap paths. #}
out_x:
    SET LR5 CR0 ;;
{% for b in range(ob) %}
    {{ block(b) }}
{% endfor %}
    INC LR3 {{ stride }} ;;
    BLT.S LR3 {{ cr.xend }}.L pixel_next ;;
    {{ offset('LR12', stride * in0_d3) }}
    INC LR2 {{ stride }} ;;
    BGE.S LR2 {{ cr.xend }}.H finished ;;
    {{ split_row('LR12', 'LR10', 127 + stride * in0_d3, 'y') }}
    SET LR3 CR0 ;;
    {{ offset('LR3', -padding) }}
pixel_next:
    B out_x ;;
finished:
    HALT ;;
