{# Preserve the input row order while packing four consecutive rows. #}
{% macro slot(tag) %}
    SET LR5 CR0 ; SET LR6 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
item_{{tag}}:
    MULT.EE LR5 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR9 {{cr.one}}.L ; INC LR9 1 ;;
    INC LR5 1 ; INC LR6 1 ; BLT.S LR9 LR11 partial_{{tag}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
partial_{{tag}}:
    BLT.S LR5 LR12 lane_{{tag}} ;;
    SET LR5 CR0 ; INC LR1 1 ;;
    BGE.S LR6 {{cr.items}} lane_{{tag}} ;;
    LD.MULT R0 LR1 {{cr.in0}} ;;
lane_{{tag}}:
    BLT.S LR6 {{cr.items}} item_{{tag}} ;;
{% if in0_d1 % 128 %}
    INC LR1 1 ;;
{% endif %}
{% endmacro %}
{% macro fastslot(i, tag) %}
    SET LR4 LR13 ; SET LR5 LR14 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
{% for j in range(in0_d1 // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD4 LRD6 0{% if j == 0 %} ; INC LR1 1{% endif %} ;;
{% if ((i * in0_d1 + (j + 1) * 8) % 128) == 0 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR6 LR13 ; SET LR7 LR14 ;;
{% else %}
    ADDBI LRD4 8 ; ADDBI LRD6 8 ;;
{% endif %}
{% endfor %}
{% endmacro %}
{% macro group(n, tag, mask) %}
{% if in0_d1 <= 128 and in0_d1 % 8 == 0 %}
    SET LR6 LR13 ; SET LR7 LR14 ;;
{% for i in range(n) %}{{fastslot(i, tag)}}{% endfor %}
{% if (n * in0_d1) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{mask}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% else %}
    SET LR9 CR0 ;; DEC LR9 1 ;;
{% for i in range(n) %}{{slot(tag ~ '_' ~ i)}}{% endfor %}
{% if (n * in0_d1) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{mask}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR11 127 ; SET LR12 CR0 ;; INC LR12 128 ;;
batch:
{% if in0_d2 // 4 %}
    SET LR8 CR0 ;;
group_loop:
    {{group(4, 'full', cr.tail)}}
    INC LR8 1 ; BLT.S LR8 {{cr.width}} group_loop ;;
{% endif %}
{% if in0_d2 % 4 %}
    {{group(in0_d2 % 4, 'last', cr.rem)}}
{% if (4 * in0_d1 + 127) // 128 > ((in0_d2 % 4) * in0_d1 + 127) // 128 %}
    SET LR9 CR0 ; MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
zero_padding:
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR9 1 ; BLT.S LR9 {{cr.batchstep}} zero_padding ;;
{% endif %}
{% endif %}
    INC LR10 1 ; BLT.S LR10 {{cr.batches}} batch ;;
    HALT ;;
