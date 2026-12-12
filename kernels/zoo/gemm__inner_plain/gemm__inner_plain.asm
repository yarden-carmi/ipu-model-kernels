{% set tail = s0_n % 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set f = cr.full ~ '.L' %}
{% macro dot(extra='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{f}} {{q}} ; AGG.SUM LR7 {{f}} ; INC LR7 1 {{extra}} ;;
{% endmacro %}
{% macro group(id, width) %}
    ADD LR2 LR1 CR1 ; SET LR8 {{cr.chunks}} ; LD.MULT R0 LR2 {{cr.in0}} ;;
{{id}}_chunk:
    SET LR7 LR6 ; LD.MULT.CYCLIC LR5 {{cr.w}} LR0 ; INC LR5 1 ; DEC LR8 1 {% if width == 1 %}; BEQ LR8 CR1 {{id}}_drain{% endif %} ;;
{% for i in range(width - 1) %}
    {{dot('; LD.MULT.CYCLIC LR5 ' ~ cr.w ~ ' LR0 ; INC LR5 1' ~ (' ; BEQ LR8 CR0 ' ~ id ~ '_drain' if loop.last else ''))}}
{% endfor %}
    {{dot('; LD.MULT R0 LR2 ' ~ cr.in0 ~ ' ; INC LR2 1 ; B ' ~ id ~ '_chunk')}}
{{id}}_drain:
    {{dot()}}
{% endmacro %}
{% macro tile(id, width, ds) %}
    LD.MULT R0 LR3 {{cr.in1}} ; SET LR6 LR11 ;;
    MULT.VE LR0 CR1 0 LR0 {{f}} {{cr.qf_in1}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{cr.w}} ; INC LR5 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{f}} {{q}} ; ACC.ADD ;;
{% if width >= 32 %}
    SET LR9 CR0 ;;
    INC LR9 {{width // 32}} ;;
{{id}}_group:
    {{group(id ~ '_full', 32)}}
    INC LR6 32 ; DEC LR9 1 ; BNE LR9 CR1 {{id}}_group ;;
{% endif %}
{% if width % 32 %}
    {{group(id ~ '_tail', width % 32)}}
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR10 {{cr.s0_m}} ; DEC LR1 1 ; DEC LR11 1 ;;
row:
    SET LR5 LR11 ; SET LR4 {{cr.full_tiles}} ;;
{% if s0_n >= 128 %}
full_tile:
    {{tile('full', 128, cr.full)}}
    DEC LR4 1 ; BNE LR4 CR1 full_tile ;;
{% endif %}
{% if tail %}
    {{tile('tail', tail, cr.tail)}}
{% endif %}
    ADD LR1 LR1 {{cr.chunks}} ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
