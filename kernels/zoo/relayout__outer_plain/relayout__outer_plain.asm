    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR14 CR0 ; SET LR10 CR0 ;;
batch:
    SET LR12 LR2 ; SET LR11 CR0 ; SET LR15 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
channel:
    SET LR3 LR12 ; SET LR8 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
    {% macro next_element() %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.src_stride }} ; ADDBI LRD6 1 ;;
    {% endmacro %}
    {% if in0_d2 // 128 %}
element:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    SET LR8 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.src_stride }} ;;
element_group:
    {% for i in range(8) %}{{ next_element() }}{% endfor %}
    INC LR8 1 ;; BLT.S LR8 {{ cr.block_count }} element_group ;;
    {% for i in range(6) %}{{ next_element() }}{% endfor %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ; ADD LR3 LR3 {{ cr.src_stride }} ; INC LR10 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    BLT.S LR10 {{ cr.full_width_count }} element ;;
    {% endif %}
    {% if in0_d2 % 128 %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    SET LR8 CR0 ;;
    {% if in0_d2 % 128 > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.src_stride }} ;;
    {% if (in0_d2 % 128 - 2) // 8 %}
tail_group:
    {% for i in range(8) %}{{ next_element() }}{% endfor %}
    INC LR8 1 ;; BLT.S LR8 {{ cr.tail_groups }} tail_group ;;
    {% endif %}
    {% for i in range((in0_d2 % 128 - 2) % 8) %}{{ next_element() }}{% endfor %}
    {% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 {% if in0_d2 % 128 > 1 %}; ADDBI LRD6 1{% endif %} ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endif %}
    SET LR10 CR0 ; ADDBI LRD4 1 ; INC LR11 1 ;; INC LR15 1 ;;
    BLT.S LR15 {{ cr.full }} no_chunk ;;
    SET LR15 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;; INC LR12 1 ;;
no_chunk:
    BLT.S LR11 {{ cr.channels_limit }} channel ;;
    ADD LR2 LR2 {{ cr.out_skip }} ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.batches_limit }} batch ;;
    HALT ;;
