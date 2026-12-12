{% macro group(n, tag, tailds, zero_rows) %}
    SET LR3 CR0 ; SUB LR6 LR0 CR1 ;;
{{tag}}_slot:
    SUB LR5 LR0 CR1 ; SET LR7 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
{{tag}}_element:
    MULT.EE LR5 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.one}}.L ; INC LR5 1 ; INC LR6 1 ; INC LR7 1 ;;
    BNE LR6 LR14 {{tag}}_not_full ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SUB LR6 LR0 CR1 ;;
{{tag}}_not_full:
    BEQ LR7 LR12 {{tag}}_row_done ;;
    BNE LR5 LR14 {{tag}}_element ;;
    SUB LR5 LR0 CR1 ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ; B {{tag}}_element ;;
{{tag}}_row_done:
    INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{n}} {{tag}}_slot ;;
{% if tailds %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{tailds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% if zero_rows %}
    SET LR10 CR0 ;;
{{tag}}_zero:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
    INC LR10 1 ; BLT.S LR10 LR13 {{tag}}_zero ;;
{% endif %}
{% endmacro %}
{% macro fast_group(n, tag, tailds, zero_rows) %}
{% for slot in range(n) %}
    INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; SET LR4 {{cr.idx_lo}} ; SET LR5 {{cr.idx_hi}} ;;
    SET LR6 {{cr.idx_lo}} ; SET LR7 {{cr.idx_hi}} ;;
{% if (slot * in0_d3) % 128 %}
    ADDBI LRD6 {{(slot * in0_d3) % 128}} ;;
{% endif %}
{% for block in range(in0_d3 // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD4 LRD6 0 ; {% if block %}ADDBI LRD4 8 ; ADDBI LRD6 8 ;{% endif %} ;;
{% if ((slot * in0_d3 + (block + 1) * 8) % 128) == 0 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% endfor %}
{% endfor %}
{% if tailds %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{tailds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% if zero_rows %}
    SET LR10 CR0 ;;
{{tag}}_zero:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
    INC LR10 1 ; BLT.S LR10 LR13 {{tag}}_zero ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ; DEC LR2 1 ;;
{% if in0_d3 <= 64 and in0_d3 % 8 == 0 and 128 % in0_d3 == 0 %}
    DEC LR1 1 ;;
{% endif %}
plane:
{% if in0_d2 // 9 %}
    SET LR8 CR0 ;;
group_loop:
{% if in0_d3 <= 64 and in0_d3 % 8 == 0 and 128 % in0_d3 == 0 %}
    {{fast_group(9, 'full_group', cr.full_tail if (in0_d3 * 9) % 128 else '', 0)}}
{% else %}
    {{group(cr.nine_bound, 'full_group', cr.full_tail if (in0_d3 * 9) % 128 else '', 0)}}
{% endif %}
    INC LR8 1 ; BLT.S LR8 {{cr.groups_bound}} group_loop ;;
{% endif %}
{% if in0_d2 % 9 %}
{% if in0_d3 <= 64 and in0_d3 % 8 == 0 and 128 % in0_d3 == 0 %}
    {{fast_group(in0_d2 % 9, 'last_group', cr.rem_tail if (in0_d3 * (in0_d2 % 9)) % 128 else '', ((in0_d3 * 9 + 127) // 128) - ((in0_d3 * (in0_d2 % 9) + 127) // 128))}}
{% else %}
    {{group(cr.rem_bound, 'last_group', cr.rem_tail if (in0_d3 * (in0_d2 % 9)) % 128 else '', ((in0_d3 * 9 + 127) // 128) - ((in0_d3 * (in0_d2 % 9) + 127) // 128))}}
{% endif %}
{% endif %}
    INC LR9 1 ; BLT.S LR9 LR15 plane ;;
    HALT ;;
