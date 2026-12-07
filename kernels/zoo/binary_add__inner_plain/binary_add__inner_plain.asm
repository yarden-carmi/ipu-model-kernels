{# LR3 walks the source rows; byte 7 of LRD4 is the destination lane.
   MULT.EE broadcasts, so the source lane can equal the destination lane. #}
{% macro gather(tag, count, limit, mask) %}
    SET LR5 {{ cr.lane_start }} ; LD.MULT R0 LR3 {{ cr.in0 }} ; SET LR10 {{ limit }} ;;
{% if count > 1 %}
gather_{{ tag }}:
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD4 7 ; LD.MULT R0 LR3 {{ cr.in0 }} ; ADD LR3 LR3 {{ cr.blocks }} ; DEC LR10 1 ; ADD LR5 LR5 {{ cr.lane_step }} ; BLT.S LR0 LR10 gather_{{ tag }} ;;
{% endif %}
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD4 7 ; ADD LR5 LR5 {{ cr.lane_step }} ; ADD LR3 LR3 {{ cr.blocks }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}

    INC LR7 128 ;;
batch:
    SET LR2 LR8 ; SET LR11 LR15 ; SET LR6 CR0 ;;
column:
    SET LR3 LR2 ; SET LR13 {{ cr.full_chunks }} ;;
{% if out0_d1 >= 128 %}
full:
    {{ gather('full', 128, 'LR14', 'CR15.L') }}
    DEC LR13 1 ; BNE LR13 CR1 full ;;
{% endif %}
{% if out0_d1 % 128 %}
    {{ gather('tail', out0_d1 % 128, cr.tail_count, cr.tail ~ '.L') }}
{% endif %}
    INC LR6 1 ; DEC LR11 1 ; BEQ LR11 CR1 next_batch ;;
    BLT.S LR6 LR7 column ;;
    INC LR2 1 ; SET LR6 CR0 ; BNE LR11 CR0 column ;;
next_batch:
    ADD LR8 LR8 {{ cr.batch_stride }} ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
    HALT ;;
