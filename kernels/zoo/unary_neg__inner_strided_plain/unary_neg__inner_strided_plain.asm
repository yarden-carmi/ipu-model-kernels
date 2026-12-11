{% macro move(src) %}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD4 8 ; ADDBI LRD6 8 ;;
{% endmacro %}
{% macro turn(src, delta) %}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD4 {{ delta }} ; ADDBI LRD6 8 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ; DEC LR2 1 ;;
pixel:
    SET LR8 CR0 ;;
group:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    SET LR4 {{ cr.lo }} ; SET LR5 {{ cr.hi }} ; SET LR6 {{ cr.lo }} ;;
    SET LR7 {{ cr.hi }} ;;
    ADDBI LRD4 32 ;;
    MULT.RC.VE LR0 {{ cr.neg }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
{% for i in range(3) %}{{ move(cr.neg) }}{% endfor %}
    {{ turn('CR1', -56) }}
{% for i in range(3) %}{{ move('CR1') }}{% endfor %}
    {{ turn(cr.neg, 72) }}
{% for i in range(3) %}{{ move(cr.neg) }}{% endfor %}
    {{ turn('CR1', -56) }}
{% for i in range(3) %}{{ move('CR1') }}{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.groups }} group ;;
    ADD LR1 LR1 {{ cr.skip }} ; INC LR3 1 ; BLT.S LR3 {{ cr.pixels }} pixel ;;
    HALT ;;
