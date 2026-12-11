{# For j=2k and 2k+1, the four numerators over D=2*W-1 are
   k, D-k, W+k, W-1-k.  The first pair is fixed up at x[0]. #}
{% set full = cr.full_one ~ '.L' %}
{% set one = cr.full_one ~ '.H' %}
{% set block = cr.tail_block ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set activation = act_out0 | default('identity') %}
{% macro make_weights(tag, start, decreasing, offset=0) %}
    {{ start }} ; SET LR6 CR{{ offset }} ; SET LR8 LR2 ;;
    SET LR4 CR0 ;;
{{ tag }}_subgroup:
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR4 8 ;;
    {% if offset %}ADD LR10 LR4 CR1 ;;{% endif %}
    BGE.S LR8 LR14 {{ tag }}_skip ;;
{{ tag }}_lane:
    SET LR7 LR5 ; MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR6 {{ one }} ;;
{{ tag }}_coarse:
    BLT.S LR7 LR9 {{ tag }}_fine ;;
    MULT.EE LR0 {{ cr.unit }} 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR6 {{ block }} ; DEC LR7 32 ; B {{ tag }}_coarse ;;
{{ tag }}_fine:
    BEQ LR7 CR0 {{ tag }}_next ;;
{{ tag }}_add:
    MULT.EE LR0 {{ cr.unit }} 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR6 {{ one }} ; DEC LR7 1 ; BNE LR7 CR1 {{ tag }}_add ;;
{{ tag }}_next:
    {% if decreasing %}DEC{% else %}INC{% endif %} LR5 1 ; INC LR6 1 ; INC LR8 1 ;;
    BEQ LR8 LR14 {{ tag }}_save ;;
    BLT.S LR6 LR{{ 10 if offset else 4 }} {{ tag }}_lane ;;
    B {{ tag }}_save ;;
{{ tag }}_skip:
    SET LR6 LR4 ;;
{{ tag }}_save:
    INC LR3 1 ; ACTIVATE.QUANTIZE identity {{ full if offset else block }} {{ qi }} {{ cr.weights }} LR3 ;;
    BLT.S LR4 LR9 {{ tag }}_subgroup ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR1 ;;
    {% if i != 4 %}INC LR1 1 ;;{% endif %}
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.weights }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.weights }} ; SET LR2 CR0 ; SET LR3 CR0 ; SET LR9 CR0 ;;
    INC LR9 32 ; ADD LR11 LR14 LR14 ;;
    DEC LR11 1 ;;
weight_group:
    {{ make_weights('even_left', 'SET LR5 LR2', false) }}
    {{ make_weights('even_right', 'SUB LR5 LR11 LR2', true) }}
    {{ make_weights('odd_left', 'ADD LR5 LR14 LR2', false) }}
    SUB LR10 LR14 LR2 ;;
    DEC LR10 1 ;;
    {{ make_weights('odd_right', 'SET LR5 LR10', true, 1) }}
    INC LR2 32 ;;
    BLT.S LR2 LR14 weight_group ;;

{# One output row holds the four streams for 32 successive k.  The scatter
   is attached to the actual weighted product, with no staging of input data. #}
{% macro gather(stream, shift, edge) %}
    SET LR6 {{ cr.src_lo }} ; SET LR7 {{ cr.src_hi }} ; SET LR8 {{ cr.dst_lo }} ;;
    SET LR9 {{ cr.dst_hi }} ; SET LR4 LR10 ; SET LR5 CR0 ;;
    {% if stream or shift %}
    {% if stream %}ADDBI LRD8 {{ stream }} ; {% endif %}{% if shift < 0 %}DEC LR4 1 ; {% elif shift > 0 %}ADDBI LRD6 1 ; {% endif %}{% if edge > 0 %}INC LR5 1 ; {% endif %};;
    {% endif %}
    {% for i in range(4) %}
    MULT.RC.VV LR4 R0 0 LR5 {{ full }} {{ qi }} ; ACC.RESHAPE LRD6 LRD8 0
    {% if i != 3 or stream != 3 %}; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.weights }}{% endif %}
    {% if i != 0 %}; ADDBI LRD6 8 ; ADDBI LRD8 32{% endif %} ;;
    {% endfor %}
{% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
    SET LR15 {{ cr.slot }} ;;
input_line:
    {% if in0_d3 > 128 %}
    ADD LR4 LR1 CR1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR15 ;;
    {% endif %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR3 CR1 ; SET LR10 CR0 ; SET LR14 CR0 ;;
    LD.MULT R0 LR3 {{ cr.weights }} ;;
output_group:
    {{ gather(0, -1, 0) }}
    {{ gather(1, 0, 0) }}
    {{ gather(2, 0, 0) }}
    {{ gather(3, 1, 0) }}
    BNE LR14 CR0 store_group ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR0 {{ one }} ;;
    SET LR6 CR1 ; MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR6 {{ one }} ;;
store_group:
    INC LR14 1 ;;
    BEQ LR14 LR13 store_tail ;;
    ACTIVATE.QUANTIZE {{ activation }} {{ full }} {{ qo }} {{ cr.out0 }} LR2 ; INC LR3 1 ; INC LR10 32 ; LD.MULT R0 LR3 {{ cr.weights }} ;;
    INC LR2 1 ; B output_group ;;
store_tail:
    ACTIVATE.QUANTIZE {{ activation }} {{ cr.tail_block }}.L {{ qo }} {{ cr.out0 }} LR2 ; INC LR1 {{ (in0_d3 + 127) // 128 }} ; INC LR11 1 ;;
    INC LR2 1 ; BLT.S LR11 LR12 input_line ;;
    HALT ;;
