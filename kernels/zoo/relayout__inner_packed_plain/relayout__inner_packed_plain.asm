{# Gather pairs of packed input rows into each output height row. #}
{% macro gather(n, ds, tag) %}
    SET LR6 CR0 ; SET LR7 CR0 ;;
    DEC LR6 1 ;;
    LD.MULT R0 LR2 {{cr.in0}} ;;
gather_{{tag}}:
{% if n // 2 > 1 %}
    MULT.EE LR3 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.one}}.L ; INC LR6 1 ;;
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.one}}.L ; INC LR6 1 ; ADD LR2 LR2 {{cr.input_stride}} ; INC LR7 1 ; LD.MULT R0 LR2 {{cr.in0}} ; BLT.S LR7 LR8 gather_{{tag}} ;;
{% endif %}
    MULT.EE LR3 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.one}}.L ; INC LR6 1 ;;
{% if n > 1 %}
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.one}}.L ; INC LR6 1 ; ADD LR2 LR2 {{cr.input_stride}} ;;
{% if n % 2 %}
    LD.MULT R0 LR2 {{cr.in0}} ;;
    MULT.EE LR3 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.one}}.L ; INC LR6 1 ;;
{% endif %}
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR9 CR0 ; DEC LR5 1 ;;
plane:
    SET LR3 CR0 ; SET LR10 CR0 ;;
column:
    SET LR2 LR1 ; ADD LR4 LR3 {{cr.in0_d3}} ;;
{% if in0_d2 // 128 %}
    SET LR11 CR0 ; SET LR8 CR0 ;;
    INC LR8 62 ;;
full_chunk:
    {{gather(128, cr.full_ds, 'full')}}
    INC LR11 1 ;;
    {% if in0_d2 // 128 > 1 %}BLT.S LR11 {{cr.chunk_count}} full_chunk ;;{% endif %}
{% endif %}
{% if in0_d2 % 128 %}
    SET LR8 CR0 ;;
    INC LR8 {{ [0, (in0_d2 % 128) // 2 - 2] | max }} ;;
    {{gather(in0_d2 % 128, cr.out_tail, 'tail')}}
{% endif %}
    INC LR3 1 ; INC LR10 1 ; BLT.S LR10 {{cr.width_bound}} column ;;
    ADD LR1 LR1 {{cr.plane_stride}} ; INC LR9 1 ; BLT.S LR9 {{cr.plane_bound}} plane ;;
    HALT ;;
