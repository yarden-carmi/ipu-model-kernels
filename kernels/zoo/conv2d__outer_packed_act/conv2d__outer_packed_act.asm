{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set unroll_y = kh <= 3 %}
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
    SET LR15 LR6 ; SET LR9 CR0 ; SET LR8 LR7 ;;
    SET LR0 CR0 ;; INC LR0 {{ [128 // in0_d2, 1] | max }} ;;
row_loop_{{tag}}:
    BLT.S LR8 LR0 row_done_{{tag}} ;;
    SUB LR8 LR8 LR0 ; INC LR9 {{ (in0_d2 * ([128 // in0_d2, 1] | max) + 127) // 128 }} ;; B row_loop_{{tag}} ;;
row_done_{{tag}}:
{% for i in range(([128 // in0_d2, 1] | max) - 1) %}
    BEQ LR8 CR0 lane_done_{{tag}} ;; {{ offset('LR15', in0_d2) }} DEC LR8 1 ;;
{% endfor %}
lane_done_{{tag}}:
    SET LR0 CR0 ; SET LR8 CR0 ;;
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
    SET LR7 LR3 ;;
{% for kx in range(kw) %}
    {{ tap(yt ~ '_' ~ kx, ky) }}
{% if not loop.last %}    INC LR7 1 ;;{% endif %}
{% endfor %}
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
