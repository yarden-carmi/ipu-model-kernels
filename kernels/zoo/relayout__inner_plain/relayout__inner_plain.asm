{# Input items are separately padded; output packs groups of sixteen. #}
{% if in0_d2 % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
batch:
    SET LR3 CR0 ;;
    LD.MULT R0 LR1 {{cr.in0}} ;;
{% if in0_d1 * (in0_d2 // 128) > 1 %}
copy_batch:
    MULT.VE LR0 CR1 0 LR0 {{cr.active}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR3 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{cr.in0}} ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.active}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; BLT.S LR3 {{cr.count}} copy_batch ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{cr.active}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR2 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.active}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% if in0_d1 % 16 %}
    SET LR9 CR0 ;;
pad_batch:
    MULT.EE LR0 CR0 0 LR0 {{cr.active}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR2 1 ; INC LR9 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; BLT.S LR9 {{cr.pad_rows}} pad_batch ;;
{% endif %}
    DEC LR11 1 ;;
    BNE LR11 CR0 batch ;;
    HALT ;;
{% else %}
{# Gather a packed group, retaining each partial output row in the accumulator. #}
{% macro group(n, tag, ds) %}
    SET LR4 CR0 ; SET LR5 CR0 ;;
{{tag}}_item:
    SET LR6 CR0 ; SET LR7 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
{{tag}}_element:
    MULT.EE LR7 CR1 0 LR0 {{cr.active}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.active}}.H ; INC LR6 1 ;;
    INC LR7 1 ; INC LR5 1 ;;
    BNE LR5 {{cr.full}} {{tag}}_notfull ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.active}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
{{tag}}_notfull:
    BEQ LR6 {{cr.width}} {{tag}}_item_end ;;
    BNE LR7 {{cr.full}} {{tag}}_element ;;
    INC LR1 1 ; SET LR7 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ; B {{tag}}_element ;;
{{tag}}_item_end:
    INC LR1 1 ; INC LR4 1 ;;
    BLT.S LR4 {% if n == 16 %}{{cr.sixteen}}{% else %}{{cr.last_count}}{% endif %} {{tag}}_item ;;
{% if (n * in0_d2) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% if n < 16 and (16 * in0_d2 + 127) // 128 > (n * in0_d2 + 127) // 128 %}
    SET LR9 CR0 ;;
{{tag}}_padding:
    MULT.EE LR0 CR0 0 LR0 {{cr.active}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR2 1 ; INC LR9 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; BLT.S LR9 {{cr.pad_rows}} {{tag}}_padding ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
batch:
{% if in0_d1 // 16 %}
    SET LR8 CR0 ;;
groups:
    {{group(16, 'full', cr.tail ~ '.L')}}
    INC LR8 1 ;;
    BLT.S LR8 {{cr.groups}} groups ;;
{% endif %}
{% if in0_d1 % 16 %}
    {{group(in0_d1 % 16, 'last', cr.last_tail ~ '.L')}}
{% endif %}
    DEC LR11 1 ;;
    BNE LR11 CR0 batch ;;
    HALT ;;
{% endif %}
