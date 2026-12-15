{# Traverse output in d2,d1,d0 order, gathering input lanes. #}
{% macro chunk(name, limit) %}
    SET LR5 CR0 ;;
pixel_{{name}}:
    SET LR6 CR0 ; SET LR7 LR1 ;;
row_{{name}}:
    SET LR8 LR7 ; SET LR9 CR0 ; SET LR10 CR0 ;;
{% if in0_d0 <= 32 %}
{% for i in range(in0_d0) %}
    LD.MULT R0 LR8 {{cr.in0}} ;;
    MULT.EE LR5 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR10 {{cr.one}}.L ; ADD LR8 LR8 {{cr.stride}} ;;
    INC LR10 1 ;;
{% endfor %}
{% else %}
element_{{name}}:
    LD.MULT R0 LR8 {{cr.in0}} ;;
    MULT.EE LR5 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR10 {{cr.one}}.L ; ADD LR8 LR8 {{cr.stride}} ; INC LR9 1 ;;
{% if in0_d0 > 128 %}
    INC LR10 1 ;;
    BLT.S LR10 {{lr.size128}} skip_store_{{name}} ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR10 CR0 ;;
skip_store_{{name}}:
    BLT.S LR9 {{cr.d0_limit}} element_{{name}} ;;
{% else %}
    INC LR10 1 ; BLT.S LR9 {{cr.d0_limit}} element_{{name}} ;;
{% endif %}
{% endif %}
{% if in0_d0 % 128 != 0 or in0_d0 <= 128 %}
    ACTIVATE.QUANTIZE identity {{cr.out_tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
    ADD LR7 LR7 {{cr.in_chunks}} ; INC LR6 1 ; BLT.S LR6 {{cr.d1_limit}} row_{{name}} ;;
    INC LR5 1 ; BLT.S LR5 {{limit}} pixel_{{name}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR2 1 ;;
{% if in0_d0 == 1 and in0_d1 == 1 %}
{% macro scalar_chunk(name, limit) %}
    SET LR5 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
scalar_{{name}}:
    MULT.EE LR5 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR0 {{cr.one}}.L ;;
    ACTIVATE.QUANTIZE identity {{cr.one}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR5 1 ; BLT.S LR5 {{limit}} scalar_{{name}} ;;
{% endmacro %}
{% if in0_d2 > 128 %}
scalar_chunks:
    {{ scalar_chunk('full', lr.full_limit) }}
    INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{cr.chunk_limit}} scalar_chunks ;;
{% endif %}
    {{ scalar_chunk('last', cr.last_limit) }}
{% else %}
{% if in0_d2 > 128 %}
chunk_loop:
    {{ chunk('full', lr.full_limit) }}
    INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{cr.chunk_limit}} chunk_loop ;;
{% endif %}
    {{ chunk('last', cr.last_limit) }}
{% endif %}
    HALT ;;
