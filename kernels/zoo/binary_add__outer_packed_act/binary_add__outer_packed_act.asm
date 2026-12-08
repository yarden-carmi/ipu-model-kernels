{% set blocks = (in1_d1 + 127) // 128 %}
{% set pairs = out0_d3 // 2 %}
{% set direct = in0_d2 % 16 <= 3 or in0_d2 % 16 >= 13 %}
{# Each in1 row holds channels, not y positions. Broadcast one channel and
   reduce one element into its y lane, keeping the sum unquantized until ReLU. #}
{% macro gather(block, x) %}
gather_{{ block }}_{{ x }}:
    MULT.EE LR1 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; INC LR6 1 ; ADD LR5 LR5 {{ cr.transpose_stride }} ; LD.MULT R0 LR5 {{ cr.in1 }} ; BLT.S LR6 LR7 gather_{{ block }}_{{ x }} ;;
    MULT.EE LR1 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; INC LR6 1 ; INC LR4 1 ; INC LR2 {{ blocks }} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.store_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
{% macro seed_first() %}
    INC LR3 1 ; SET LR5 LR2 ; SET LR6 {{ cr.store_start }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} {% if not direct %}; SET LR10 {{ cr.lanes_lo }} ; SET LR11 {{ cr.lanes_hi }}{% endif %} ;;
{% endmacro %}
    SET LR3 {{ cr.store_start }} ; SET LR4 {{ cr.store_start }} ; SET LR7 CR0 ;;
    INC LR7 {{ in1_d2 - 2 }} ; SET LR9 CR0 ;;
    INC LR9 {{ pairs - 1 }} {% if direct %}; INC LR12 {{ in0_d2 }}{% endif %} ;;
{% for block in range(blocks) %}
    SET LR1 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR14 {{ (128 if in1_d1 - block * 128 >= 128 else in1_d1 - block * 128) - 1 }} ; INC LR15 {{ block }} ;;
channel_{{ block }}:
    SET LR2 LR15 ; SET LR8 CR0 ;;
pair_{{ block }}:
    {{ seed_first() }}
    {{ gather(block, 0) }}
{% if direct %}
    MULT.RC.VE LR12 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 LR2 ; SET LR6 {{ cr.store_start }} ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
{% else %}
    # The second packed window can start at an illegal cyclic index.
    # Extract it into the active output lanes before gathering in1.
    SET LR12 {{ cr.lanes_lo }} ; SET LR13 {{ cr.lanes_hi }} ; ADDB LRD10 {{ cr.packed_offset }} ;;
{% for chunk in range((in0_d2 + 7) // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 0 {% if chunk %}; ADDBI LRD10 8 ; ADDBI LRD12 8{% else %}; SET LR5 LR2{% endif %} {% if loop.last %}; SET LR6 {{ cr.store_start }} ; LD.MULT R0 LR5 {{ cr.in1 }}{% endif %} ;;
{% endfor %}
{% endif %}
    {{ gather(block, 1) }}
    INC LR8 1 ; BLT.S LR8 LR9 pair_{{ block }} ;;
{% if out0_d3 % 2 %}
    {{ seed_first() }}
    {{ gather(block, 2) }}
{% endif %}
    INC LR1 1 ; BLT.S LR1 LR14 channel_{{ block }} ;;
{% endfor %}
    HALT ;;
