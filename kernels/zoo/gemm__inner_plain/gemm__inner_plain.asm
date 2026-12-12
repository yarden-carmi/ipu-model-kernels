{# R0 holds one K chunk. Cyclic slot zero streams the output-channel vectors. #}
{% set ds = cr.full ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% macro chunk(label, count) %}
    LD.MULT R0 LR3 {{cr.in0}} ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR3 1 ; INC LR5 {{count - 1}} ;;
{{label}}:
    {% for digit in range(3) %}
    MULT.RC.VE LR0 {{'LR9' if loop.last else 'LR4'}} 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1{% if loop.last %} ; INC LR4 1 ; BLT.S LR4 LR5 {{label}}{% else %} ; SET LR9 LR4{% endif %} ;;
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
row:
    SET LR2 CR0 ; SET LR7 CR0 ;;
    DEC LR2 1 ;;
tile:
    LD.MULT R0 LR6 {{cr.in1}} ; SET LR3 LR1 ; INC LR7 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{cr.qf_in1}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ;;
    {% for digit in range(3) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ;;
    {% endfor %}
    {% if s0_k // 128 %}
    SET LR8 CR0 ;;
full_chunk:
    {{chunk('full_lane', 128)}}
    INC LR8 1 ; BLT.S LR8 {{cr.whole_chunks}} full_chunk ;;
    {% endif %}
    {% if s0_k % 128 %}
    {{chunk('tail_lane', s0_k % 128)}}
    {% endif %}
    INC LR2 1 ;;
    {% if s0_n % 128 %}
    BEQ LR7 {{cr.tiles}} tail_store ;;
    {% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR6 ;;
    INC LR6 1 ; BLT.S LR7 {{cr.tiles}} tile ;;
    {% if s0_n % 128 %}
    B next_row ;;
tail_store:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR6 ;;
    INC LR6 1 ;;
next_row:
    {% endif %}
    SET LR1 LR3 ; BLT.S LR3 {{cr.input_rows}} row ;;
    HALT ;;
