{% macro group(label, items, valid) %}
    ADD LR3 LR10 LR4 ; SET LR5 CR0 ;;
    SET LR1 CR0 ; LD.MULT R0 LR3 {{cr.in0}} ;;
{% if valid // 128 %}
{{label}}_chunk:
    DEC LR5 1 ;;
{{label}}_pixel:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.full}}.H ; ADD LR3 LR3 {{cr.blocks}} ; INC LR5 1 ; BLT.S LR5 LR13 {{label}}_pixel ; LD.MULT R0 LR3 {{cr.in0}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR1 1 ; SET LR5 CR0 ; BLT.S LR1 {{items}} {{label}}_chunk ;;
{% endif %}
{% if valid % 128 %}
    SET LR5 CR0 ; SET LR7 CR0 ;;
    DEC LR5 1 ;;
{% if valid % 128 >= 2 %}
    INC LR7 {{ valid % 128 - 2 }} ;;
{% else %}
    DEC LR7 1 ;;
{% endif %}
{{label}}_tail:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.full}}.H ; ADD LR3 LR3 {{cr.blocks}} ; INC LR5 1 ; BLT.S LR5 LR7 {{label}}_tail ; LD.MULT R0 LR3 {{cr.in0}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.lastmask}}.{% if label == 'full' %}H{% else %}L{% endif %} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR1 1 ;;
{% endif %}
{% if (9 * in0_d3 + 127) // 128 > (valid + 127) // 128 %}
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
{{label}}_zero:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR1 1 ; BLT.S LR1 {{lr.group_rows}} {{label}}_zero ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR11 CR0 ; SET LR13 CR0 ; DEC LR2 1 ;;
    INC LR13 126 ;;
batch:
    SET LR6 CR0 ; SET LR4 CR0 ; SET LR9 CR0 ;;
channel:
    SET LR10 LR11 ; SET LR12 CR0 ;;
{% if in0_d2 // 9 %}
group:
    {{ group('full', cr.groupitems, 9 * in0_d3) }}
    ADD LR10 LR10 {{cr.groupstride}} ; INC LR12 1 ; BLT.S LR12 {{lr.groupcount}} group ;;
{% endif %}
{% if in0_d2 % 9 %}
    {{ group('last', cr.lastitems, (in0_d2 % 9) * in0_d3) }}
{% endif %}
    INC LR6 1 ; INC LR9 1 ; BLT.S LR6 {{cr.lanes}} lane_ok ;;
    SET LR6 CR0 ; INC LR4 1 ;;
lane_ok:
    BLT.S LR9 {{cr.channels}} channel ;;
    ADD LR11 LR11 {{cr.batchstride}} ; INC LR8 1 ; BLT.S LR8 {{cr.batches}} batch ;;
    HALT ;;
