{# Walk each channel's width in groups of four.  Height is the output
   lane axis; each source row contributes one element to that axis. #}
{% macro width(suffix) %}
    SET LR9 LR8 ; SET LR11 CR0 ;;
height_{{ suffix }}:
    {% if 4 * in0_d2 < 128 %}
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR9 LR9 {{ cr.height_stride }} ; INC LR11 1 ;;
    ADDBI LRD6 1 ; BLT.S LR11 {{ cr.height }} height_{{ suffix }} ;;
    {% else %}
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; INC LR15 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR9 LR9 {{ cr.height_stride }} ; INC LR11 1 ; BEQ LR15 {{ cr.lanes }} store_{{ suffix }} ;;
    ADDBI LRD6 1 ;;
next_{{ suffix }}:
    BLT.S LR11 {{ cr.height }} height_{{ suffix }} ;;
    {% endif %}
    ADDBI LRD4 1 ; INC LR3 1 ;;
    BNE LR3 {{ cr.lanes }} advance_{{ suffix }} ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;; INC LR8 1 ;;
advance_{{ suffix }}:
    {% if 4 * in0_d2 >= 128 %}
    BEQ LR0 LR0 end_{{ suffix }} ;;
store_{{ suffix }}:
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; SET LR15 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; BEQ LR0 LR0 next_{{ suffix }} ;;
end_{{ suffix }}:
    {% endif %}
{% endmacro %}
{% macro channel(slot, tag) %}
    SET LR8 LR12 ; SET LR3 CR0 ; SET LR4 CR0 ;; INC LR8 {{ (slot * in0_d3) // 128 }} ; SET LR5 CR0 ;;
    INC LR3 {{ (slot * in0_d3) % 128 }} ; ADDBI LRD4 {{ (slot * in0_d3) % 128 }} ; SET LR6 CR0 ;; SET LR7 CR0 ; SET LR15 CR0 ; SET LR10 CR0 ;;
    {% if in0_d3 // 4 %}
widths_{{ tag }}:
    {% for i in range(4) %}{{ width(tag ~ '_' ~ i) }}{% endfor %}
    {% if (4 * in0_d2) % 128 %}
    ACTIVATE.QUANTIZE identity {{ cr.group_mask_new }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; SET LR15 CR0 ; SET LR6 CR0 ;; SET LR7 CR0 ;;
    {% endif %}
    INC LR10 1 ; BLT.S LR10 {{ cr.width_groups }} widths_{{ tag }} ;;
    {% endif %}
    {% if in0_d3 % 4 %}
    {% for i in range(in0_d3 % 4) %}{{ width(tag ~ '_tail_' ~ i) }}{% endfor %}
    {% if ((in0_d3 % 4) * in0_d2) % 128 %}
    ACTIVATE.QUANTIZE identity {{ cr.tail_mask_new }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {% endif %}
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;; DEC LR2 1 ;;
batch:
    SET LR12 LR1 ; SET LR13 CR0 ;;
    {% if in0_d1 // 4 %}
channels:
    {% for c in range(4) %}{{ channel(c, 'full_' ~ c) }}{% endfor %}
    ADD LR12 LR12 {{ cr.src_group_rows }} ; INC LR13 1 ; BLT.S LR13 {{ lr.channel_groups }} channels ;;
    {% endif %}
    {% for c in range(in0_d1 % 4) %}{{ channel(c, 'last_' ~ c) }}{% endfor %}
    ADD LR1 LR1 {{ cr.src_batch_rows }} ; BLT.S LR1 {{ cr.src_batch_end }} batch ;;
    HALT ;;
