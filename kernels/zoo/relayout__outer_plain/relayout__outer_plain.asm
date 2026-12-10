    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR12 CR0 ;;
plane:
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR4 CR0 ;; SET LR5 CR0 ;;
height:
    SET LR3 LR2 ; SET LR6 CR0 ; SET LR7 CR0 ;; SET LR8 CR0 ; SET LR9 CR0 ;;
    {% if in0_d3 <= 128 %}
    {% macro item() %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.src_stride }} ;;
    ADDBI LRD6 1 ;;
    {% endmacro %}
    {% if in0_d3 >= 8 %}
width_fast:
    {% for i in range(8) %}{{ item() }}{% endfor %}
    INC LR8 1 ;; BLT.S LR8 {{ cr.width_loop_last }} width_fast ;;
    {% endif %}
    {% for i in range(in0_d3 % 8) %}{{ item() }}{% endfor %}
    {% else %}
width:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.src_stride }} ; INC LR8 1 ; INC LR9 1 ;;
    ADDBI LRD6 1 ;;
    {% if in0_d3 > 128 %}
    BLT.S LR9 {{ cr.full }} no_store ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR9 CR0 ; SET LR6 CR0 ;; SET LR7 CR0 ;;
no_store:
    {% endif %}
    BLT.S LR8 {{ cr.channels_limit }} width ;;
    {% endif %}
    {% if in0_d3 <= 128 or in0_d3 % 128 %}
    ACTIVATE.QUANTIZE identity {{ cr.tail_channels }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endif %}
    ADDBI LRD4 1 ; INC LR10 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.full }} no_chunk ;;
    SET LR11 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;; INC LR2 1 ;;
no_chunk:
    BLT.S LR10 {{ cr.height }} height ;;
    {% if in0_d2 % 128 %}
    INC LR2 1 ;;
    {% endif %}
    SUB LR2 LR2 {{ cr.src_stride }} ;; ADD LR2 LR2 {{ cr.src_skip }} ; INC LR12 1 ;; BLT.S LR12 {{ cr.batches_limit }} plane ;;
    HALT ;;
