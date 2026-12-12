{% set chunks = (in0_d2 + 127) // 128 %}
{% macro group(n, tag) %}
{% set count = n * in0_d2 %}
{% for r in range((count + 127) // 128) %}
    SET LR8 CR0 ;;
    DEC LR8 1 ;;
{% set ns = namespace(pos=r*128, end=[(r+1)*128,count]|min, segment=0) %}
{% for unused in range(128) %}
{% if ns.pos < ns.end %}
{% set item = ns.pos // in0_d2 %}
{% set channel = ns.pos % in0_d2 %}
{% set length = [ns.end - ns.pos, in0_d2 - channel, 128 - channel % 128]|min %}
    SET LR1 LR3 ; SET LR5 CR0 ;;
{% if item %}    INC LR1 {{item * in0_d0 * chunks}} ;;{% endif %}
{% if channel // 128 %}    INC LR1 {{channel // 128}} ;;{% endif %}
{% if channel % 128 %}    INC LR5 {{channel % 128}} ;;{% endif %}
    DEC LR5 1 ;;
    LD.MULT R0 LR1 {{cr.in0}} ;;
{% if length > 1 %}
    SET LR6 CR0 ;;
    INC LR6 {{channel % 128 + length - 3}} ;;
{{tag}}_{{r}}_{{ns.segment}}:
    MULT.EE LR5 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one_ds}}.L ; INC LR8 1 ; INC LR5 1 ; BLT.S LR5 LR6 {{tag}}_{{r}}_{{ns.segment}} ;;
{% endif %}
    MULT.EE LR5 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one_ds}}.L ; INC LR8 1 ; INC LR5 1 ;;
{% set ns.pos = ns.pos + length %}
{% set ns.segment = ns.segment + 1 %}
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.partial_ds if n < 16 and r == (count - 1) // 128 else cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endfor %}
{% for r in range((count + 127) // 128, (16 * in0_d2 + 127) // 128) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.zero_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR7 CR0 ;;
    SET LR9 CR0 ; DEC LR2 1 ;;
batch:
    SET LR3 LR9 ; SET LR4 CR0 ;;
{% if in0_d1 // 16 %}
full_group:
    {{group(16, 'full')}}
    ADD LR3 LR3 {{cr.group_step}} ; INC LR4 1 ; BLT.S LR4 {{cr.full_groups_last}} full_group ;;
{% endif %}
{% if in0_d1 % 16 %}
    {{group(in0_d1 % 16, 'partial')}}
{% endif %}
    ADD LR9 LR9 {{cr.batch_step}} ; INC LR7 1 ; BLT.S LR7 {{cr.batch_last}} batch ;;
    HALT ;;
