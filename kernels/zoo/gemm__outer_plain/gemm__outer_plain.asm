{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro mac(next, branch='') %}
    MULT.RC.VE LR0 LR9 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR9 1{% if next %} ; LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ; ADD LR8 LR8 {{cr.blocks}}{% endif %} {{branch}} ;;
{% endmacro %}
{% macro chunk(tag, count, repeat=false) %}
    LD.MULT R0 LR11 {{cr.w}} ; INC LR11 1 ; SET LR9 {{cr.minusone}} ;;
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ; ADD LR8 LR8 {{cr.blocks}} ;;
{% if count <= 32 %}
{% for i in range(count-1) %}
    {{mac(true)}}
{% endfor %}
{% else %}
    SET LR14 CR0 ;;
    INC LR14 {{count-3}} ;;
{{tag}}_mac:
    {{mac(true, '; BLT.S LR9 LR14 ' ~ tag ~ '_mac')}}
{% endif %}
    {{mac(false, '; DEC LR10 1 ; BNE LR10 CR1 ' ~ tag ~ '_chunk' if repeat else '')}}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 {{cr.minusone}} ; SET LR6 {{cr.minusone}} ;;
    SET LR13 {{cr.out0_d0}} ; SET LR2 CR0 ;;
batch:
    SET LR12 {{cr.out0_d2}} ;;
channel:
    SET LR4 {{cr.blocks}} ; SET LR7 LR2 ;;
tile:
    SET LR11 LR6 ; SUB LR8 LR7 {{cr.blocks}} ; SET LR10 {{cr.full_chunks}} ;;
    INC LR5 1 ; LD.MULT R0 LR5 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{cr.qf_in1}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR11 {{cr.w}} ; INC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ;;
{% if s0_k >= 128 %}
full_chunk:
    {{chunk('full', 128, true)}}
{% endif %}
{% if s0_k % 128 %}
    {{chunk('tail', s0_k % 128)}}
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR7 1 ; DEC LR4 1 ; BNE LR4 CR1 tile ;;
    SET LR6 LR11 ; DEC LR12 1 ; BNE LR12 CR1 channel ;;
    ADD LR2 LR2 {{cr.batch_stride}} ; SET LR6 {{cr.minusone}} ; DEC LR13 1 ; BNE LR13 CR1 batch ;;
    HALT ;;
