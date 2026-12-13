{# Transpose height lanes into packed output width rows, reusing a row for both heights. #}
{% macro pair(slots, tag) %}
{% if slots == 2 and in0_d3 <= 64 %}
    SET LR6 CR0 ; SET LR3 CR0 ; SET LR4 LR8 ;;
    DEC LR6 1 ; SET LR14 LR8 ; SET LR7 LR9 ;;
    INC LR3 {{in0_d3 - 1}} ; INC LR14 1 ; LD.MULT R0 LR7 {{cr.in0}} ;;
{% if in0_d3 > 1 %}
    SET LR5 CR0 ;;
{% if in0_d3 == 2 %}
    DEC LR5 1 ;;
{% else %}
    INC LR5 {{in0_d3 - 3}} ;;
{% endif %}
reuse_{{tag}}:
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.one}}.L ; INC LR6 1 ;;
    MULT.EE LR14 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR3 {{cr.one}}.L ; INC LR3 1 ; ADD LR7 LR7 {{cr.width}} ; LD.MULT R0 LR7 {{cr.in0}} ; DEC LR5 1 ; BGE.S LR5 CR0 reuse_{{tag}} ;;
{% endif %}
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.one}}.L ; INC LR6 1 ;;
    MULT.EE LR14 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR3 {{cr.one}}.L ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.pair_tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% else %}
{% for chunk in range((slots * in0_d3 + 127) // 128) %}
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% for slot in range(slots) %}
{% set begin = [chunk * 128, slot * in0_d3] | max %}
{% set end = [(chunk + 1) * 128, (slot + 1) * in0_d3] | min %}
{% set n = end - begin %}
{% if n > 0 %}
    SET LR7 LR9 ; SET LR4 LR8 ;;
{% if slot %}
    INC LR4 1 ;;
{% endif %}
{% if begin - slot * in0_d3 %}
    INC LR7 {{ (begin - slot * in0_d3) * ((in0_d2 + 127) // 128) }} ;;
{% endif %}
    LD.MULT R0 LR7 {{cr.in0}} ;;
{% if n > 1 %}
    SET LR5 CR0 ;;
{% if n == 2 %}
    DEC LR5 1 ;;
{% else %}
    INC LR5 {{n - 3}} ;;
{% endif %}
gather_{{tag}}_{{chunk}}_{{slot}}:
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.one}}.L ; INC LR6 1 ; ADD LR7 LR7 {{cr.width}} ; LD.MULT R0 LR7 {{cr.in0}} ; DEC LR5 1 ; BGE.S LR5 CR0 gather_{{tag}}_{{chunk}}_{{slot}} ;;
{% endif %}
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.one}}.L ; INC LR6 1 ;;
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {% if chunk == (slots * in0_d3 - 1) // 128 %}{% if slots == 1 %}{{cr.single_tail}}{% else %}{{cr.pair_tail}}{% endif %}{% else %}{{cr.full}}{% endif %}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endfor %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR12 CR0 ; DEC LR2 1 ;;
channel:
    SET LR9 LR10 ; SET LR13 CR0 ; SET LR8 CR0 ;;
{% if in0_d2 >= 128 %}
block:
    SET LR8 CR0 ; SET LR11 CR0 ;;
pair_loop:
    {{pair(2, 'full')}}
    INC LR8 2 ; INC LR11 1 ; BLT.S LR11 {{cr.limit64}} pair_loop ;;
    INC LR9 1 ; INC LR13 1 ; BLT.S LR13 {{cr.blocks}} block ;;
{% endif %}
{% if in0_d2 % 128 >= 2 %}
    SET LR8 CR0 ; SET LR11 CR0 ;;
partial_pair_loop:
    {{pair(2, 'partial')}}
    INC LR8 2 ; INC LR11 1 ; BLT.S LR11 {{cr.partial_pairs}} partial_pair_loop ;;
{% endif %}
{% if in0_d2 % 2 %}
    {{pair(1, 'single')}}
{% endif %}
    ADD LR10 LR10 {{cr.batchstep}} ; INC LR12 1 ; BLT.S LR12 {{cr.copy_rows}} channel ;;
    HALT ;;
