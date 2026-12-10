{% if in0_d0 == 4 and in0_d1 == 64 and in0_d2 == 192 %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR7 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR15 CR0 ;;
    INC LR14 128 ;;
    SET LR4 LR14 ;;
channel_special:
    SET LR3 LR15 ; SET LR5 CR0 ;;
column_special:
    SET LR6 CR0 ;;
batch_special:
    SET LR8 LR10 ; SET LR11 CR0 ;;
divide_64:
    BLT.S LR8 {{ cr.full_count }} divided_64 ;;
    SUB LR8 LR8 {{ cr.full_count }} ; INC LR11 1 ; B divide_64 ;;
divided_64:
    ADD LR12 LR9 LR9 ; SET LR13 CR0 ;;
    BLT.S LR8 {{ cr.half_count }} low_half ;;
    SUB LR8 LR8 {{ cr.half_count }} ; INC LR12 1 ;;
low_half:
    ADD LR13 LR8 LR8 ;;
    ADD LR13 LR13 LR13 ;;
    ADD LR13 LR13 LR11 ;;
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
    MULT.EE LR13 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; LD.MULT R1 LR3 {{ cr.in1 }} ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ; INC LR3 128 ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.d2 }} special_input_next ;;
    SET LR9 CR0 ; INC LR10 1 ;;
special_input_next:
    INC LR2 1 ; INC LR6 1 ;;
    BLT.S LR2 LR14 special_not_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR2 CR0 ;;
    INC LR1 1 ;;
special_not_full:
    BLT.S LR6 {{ cr.d0 }} batch_special ;;
    DEC LR3 255 ;;
    DEC LR3 255 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.d1 }} column_special ;;
    INC LR4 1 ; INC LR7 1 ;;
    ADD LR11 LR14 LR14 ;;
    BLT.S LR4 LR11 special_no_wrap ;;
    SET LR4 LR14 ; INC LR15 1 ;;
special_no_wrap:
    BLT.S LR7 {{ cr.d2 }} channel_special ;;
    HALT ;;
{% else %}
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
    MULT.EE LR11 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ; ADD LR9 LR9 CR10 ; INC LR8 1 ;;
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
    ADD LR5 LR5 CR13 ; INC LR6 1 ;;
    BLT.S LR6 CR11 groups ;;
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
{% endif %}
