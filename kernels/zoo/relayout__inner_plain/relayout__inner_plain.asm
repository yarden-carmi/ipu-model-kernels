{# Gather channel planes into the reader's four-height packed rows. #}
{% macro group(tag, slots) %}
    SET LR5 CR0 ; SET LR4 LR8 ;;
    DEC LR5 1 ;;
{% for s in range(slots) %}
{% if in0_d1 <= 32 %}
    SET LR3 LR4 ; LD.MULT R0 LR3 {{cr.in0}} ;;
{% for c in range(in0_d1) %}
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 {% if not loop.last %}; ADD LR3 LR3 {{cr.plane}} ; LD.MULT R0 LR3 {{cr.in0}}{% endif %}{% if (s * in0_d1 + c) % 128 == 127 %} ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1{% endif %} ;;
{% if (s * in0_d1 + c) % 128 == 127 and not (loop.last and s == slots - 1) %}
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
{% endif %}
{% endfor %}
    ADD LR4 LR4 {{cr.widthrows}} ;;
{% else %}
    SET LR3 LR4 ; SET LR7 CR0 ; LD.MULT R0 LR3 {{cr.in0}} ;;
{{tag}}_channel_{{s}}:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR3 LR3 {{cr.plane}} ; INC LR5 1 ; INC LR7 1 ;;
    BLT.S LR5 LR14 {{tag}}_no_store_{{s}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
{{tag}}_no_store_{{s}}:
    BLT.S LR7 {{cr.channels}} {{tag}}_channel_{{s}} ; LD.MULT R0 LR3 {{cr.in0}} ;;
    ADD LR4 LR4 {{cr.widthrows}} ;;
{% endif %}
{% endfor %}
{% if (slots * in0_d1) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.{{ 'H' if tag == 'full' else 'L' }} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% set pads = (4 * in0_d1 + 127) // 128 - (slots * in0_d1 + 127) // 128 %}
{% for p in range(pads) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.one}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; DEC LR2 1 ;;
    SET LR14 CR0 ;;
    INC LR14 127 ;;
batch:
    SET LR6 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
width:
    ADD LR8 LR10 LR13 ; SET LR9 CR0 ;;
{% if in0_d2 // 4 %}
group:
    {{group('full', 4)}}
    ADD LR8 LR8 {{cr.groupstep}} ; INC LR9 1 ; BLT.S LR9 {{cr.groups}} group ;;
{% endif %}
{% if in0_d2 % 4 %}
    {{group('partial', in0_d2 % 4)}}
{% endif %}
    INC LR6 1 ; INC LR12 1 ; BLT.S LR6 LR14 lane_ok ;;
    SET LR6 CR0 ; INC LR13 1 ;;
lane_ok:
    BLT.S LR12 LR15 width ;;
    ADD LR10 LR10 {{cr.batchstep}} ; INC LR11 1 ; BLT.S LR11 {{cr.batches}} batch ;;
    HALT ;;
