{% macro group(count, name) %}
{% if out0_d0 == 1 %}
    SET LR7 CR0 ; SET LR4 LR13 ;;
    ADD LR4 LR4 LR5 ;;
item_{{ name }}:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.EE LR10 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.scalar }}.L ; LD.MULT R1 LR4 {{ cr.in1 }} ;;
    MULT.EE LR11 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR7 {{ cr.scalar }}.L ; INC LR4 {{ (in0_d2 + 127) // 128 }} ;;
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.full_count if name == 'full' else 'LR3' }} item_{{ name }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.masks }}.{{ 'L' if name == 'full' else 'H' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% else %}
    SET LR7 CR0 ; SET LR2 CR0 ; SET LR4 LR13 ;;
    ADD LR4 LR4 LR5 ;;
item_{{ name }}:
    SET LR8 CR0 ; SET LR9 LR4 ;;
element_{{ name }}:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.EE LR10 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; LD.MULT R1 LR9 {{ cr.in1 }} ;;
    MULT.EE LR11 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ; ADD LR9 LR9 {{ cr.batch_step }} ; INC LR8 1 ;;
    INC LR2 1 ;;
    BLT.S LR2 LR12 not_full_{{ name }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR2 CR0 ;;
    INC LR1 1 ;;
not_full_{{ name }}:
    BLT.S LR8 {{ cr.d0 }} element_{{ name }} ;;
    INC LR4 {{ (in0_d2 + 127) // 128 }} ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.full_count if name == 'full' else 'LR3' }} item_{{ name }} ;;
{% if (count * out0_d0) % 128 != 0 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.masks }}.{{ 'L' if name == 'full' else 'H' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endif %}
{% if name == 'tail' and ((64 * out0_d0 + 127) // 128) > ((count * out0_d0 + 127) // 128) %}
    INC LR1 {{ ((64 * out0_d0 + 127) // 128) - ((count * out0_d0 + 127) // 128) }} ;;
{% endif %}
{% endif %}
{% endmacro %}
    SET LR1 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR12 CR0 ;;
    SET LR3 CR0 ; INC LR11 128 ; INC LR12 128 ;;
channel:
    SET LR5 CR0 ;;
{% if out0_d1 // 64 > 0 %}
    SET LR6 CR0 ;;
groups:
    {{ group(64, 'full') }}
    ADD LR5 LR5 {{ cr.group_step }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.groups }} groups ;;
{% endif %}
{% if out0_d1 % 64 %}
    SET LR3 CR0 ;;
    INC LR3 {{ out0_d1 % 64 }} ;;
    {{ group(out0_d1 % 64, 'tail') }}
{% endif %}
    INC LR10 1 ; INC LR11 1 ; INC LR14 1 ;;
    BLT.S LR10 LR12 channel_next ;;
    SET LR10 CR0 ; SET LR11 LR12 ; INC LR13 1 ;;
channel_next:
    BLT.S LR14 LR15 channel ;;
    HALT ;;
