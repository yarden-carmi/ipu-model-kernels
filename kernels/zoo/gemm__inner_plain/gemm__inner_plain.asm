{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.body ~ '.L' %}
{% macro load() %}LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1{% endmacro %}
{% macro multiply(lane, first=false) %}MULT.RC.VE LR0 {{lane}} 0 LR0 {{ds}} {{iq}} ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
{% macro chunk(label, count, limit) %}
    SET LR7 CR0 ; LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ;;
    {{ load() }} ; DEC LR7 1 ;;
{% if count > 1 %}
{{label}}_lane:
    {{ multiply('LR7') }} ; {{ load() }} ; INC LR7 1 ;;
    {{ multiply('LR7') }} ; {{ load() }} ; BLT.S LR7 {{limit}} {{label}}_lane ;;
{% endif %}
    {{ multiply('LR7') }} ; {{ load() }} ; INC LR7 1 ;;
    {{ multiply('LR7') }}{% if label == 'full' %} ; DEC LR6 1 ; BNE LR6 CR1 full_chunk{% endif %} ;;
{% endmacro %}
{% macro store(size) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{size}}.L {{oq}} {{cr.out0}} LR4 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    DEC LR15 1 ;;
group:
    SET LR4 LR5 ; SET LR2 CR0 ; SET LR11 {{cr.rows}} ;;
    DEC LR2 1 ;;
row:
    SET LR3 LR15 ; SET LR6 {{cr.chunks}} ;;
    {{ load() }} ;;
    {{ multiply('CR1', true) }} ;;
{% if k // 128 %}
full_chunk:
    {{ chunk('full', 128, cr.full_limit) }}
{% endif %}
{% if k % 128 %}
    {{ chunk('tail', k % 128, cr.tail_limit) }}
{% endif %}
{% if n % 128 %}
    BNE LR5 {{cr.last_group}} store_full ;;
    {{ store(cr.tail) }}
    B stored ;;
store_full:
{% endif %}
    {{ store(cr.body) }}
stored:
    ADD LR4 LR4 {{cr.groups}} ; DEC LR11 1 ; BNE LR11 CR1 row ;;
    SET LR15 LR3 ; INC LR5 1 ; BLT.S LR5 {{cr.last_group}} group ;;
    HALT ;;
