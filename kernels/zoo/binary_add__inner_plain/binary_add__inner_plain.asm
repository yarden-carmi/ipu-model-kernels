{% macro channel(name) %}
    SET LR3 CR0 ; ADD LR4 LR9 LR5 ;;
item_{{ name }}:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; LD.MULT R1 LR4 {{ cr.in1 }} ;;
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ; ADD LR4 LR4 {{ cr.width }} ; INC LR3 1 ;;
    INC LR2 1 ; BLT.S LR2 LR13 not_full_{{ name }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; SET LR2 CR0 ;;
    INC LR11 1 ;;
not_full_{{ name }}:
    BLT.S LR3 {{ cr.d1 }} item_{{ name }} ;;
    INC LR6 1 ; INC LR7 1 ; INC LR8 1 ;;
    BLT.S LR6 LR12 channel_next_{{ name }} ;;
    SET LR6 CR0 ; SET LR7 LR12 ; INC LR5 1 ;;
channel_next_{{ name }}:
{% endmacro %}
    SET LR0 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR12 128 ;;
    SET LR13 LR12 ;;
    DEC LR13 1 ;;
batch:
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 LR12 ;;
    SET LR8 CR0 ;;
{% if out0_d2 // 2 %}
pair:
    SET LR2 CR0 ;;
    {{ channel('first') }}
    {{ channel('second') }}
{% if (out0_d1 * 2) % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.masks }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
    INC LR11 1 ;;
{% endif %}
    BLT.S LR8 {{ cr.paired }} pair ;;
{% endif %}
{% if out0_d2 % 2 %}
    SET LR2 CR0 ;;
    {{ channel('odd') }}
{% if out0_d1 % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.masks }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
    INC LR11 1 ;;
{% endif %}
{% if ((2 * out0_d1 + 127) // 128) > ((out0_d1 + 127) // 128) %}
    INC LR11 {{ ((2 * out0_d1 + 127) // 128) - ((out0_d1 + 127) // 128) }} ;;
{% endif %}
{% endif %}
    ADD LR9 LR9 {{ cr.batch_step }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.d0 }} batch ;;
    HALT ;;
