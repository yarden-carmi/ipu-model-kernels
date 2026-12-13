{# The left input is stored transposed: one row per reduction index,
   with output rows along lanes. Stream RHS chunks without staging. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.groups }} ; DEC LR2 1 ;;
batch:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.m }} ;;
row:
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 {{ cr.nchunks }} ;;
column:
    ADD LR10 LR1 LR7 ; SET LR11 LR0 ;;
    ADD LR11 LR11 LR5 ; SET LR12 {{ lr.k }} ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR8 ;;
{% if k <= 32 %}
{% for i in range(k) %}
{% if not loop.last %}
    ADD LR11 LR11 {{ cr.achunks }} ; ADD LR10 LR10 {{ cr.nchunks }} ;;
    MULT.RC.VE LR8 LR4 0 LR8 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if loop.first else '' }} ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR8 ;;
{% else %}
    MULT.RC.VE LR8 LR4 0 LR8 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if loop.first else '' }} ;;
{% endif %}
{% endfor %}
{% else %}
    ADD LR11 LR11 {{ cr.achunks }} ; ADD LR10 LR10 {{ cr.nchunks }} ;;
    MULT.RC.VE LR8 LR4 0 LR8 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR8 ; DEC LR12 1 ; BEQ LR12 CR1 last_product ;;
reduce:
    ADD LR11 LR11 {{ cr.achunks }} ; ADD LR10 LR10 {{ cr.nchunks }} ;;
    MULT.RC.VE LR8 LR4 0 LR8 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR8 ; DEC LR12 1 ; BNE LR12 CR1 reduce ;;
last_product:
    MULT.RC.VE LR8 LR4 0 LR8 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
store:
{% if n % 128 %}
    BEQ LR9 CR1 tail ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR7 1 ; DEC LR9 1 ; BNE LR9 CR1 column ;;
    B row_done ;;
{% if n % 128 %}
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endif %}
row_done:
    INC LR4 1 ; DEC LR6 1 ; BEQ LR6 CR1 batch_done ;;
    BLT.S LR4 {{ cr.lanes }} row ;;
    SET LR4 CR0 ; INC LR5 1 ; B row ;;
batch_done:
    ADD LR0 LR0 {{ cr.abatch }} ; ADD LR1 LR1 {{ cr.bbatch }} ; DEC LR3 1 ; BNE LR3 CR1 batch ;;
    HALT ;;
