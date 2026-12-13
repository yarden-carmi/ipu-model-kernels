{# For packed 64-wide keys, the two halves need separate AGG words:
   AGG has only one destination. Refill the cyclic slot on its last use. #}
{% if k == 64 and m == 1 %}
{% macro pair64(refill, loop='') %}
    MULT.RC.VV LR5 R0 0 LR5 {{ cr.dotwidth }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.dotwidth }}.L ; INC LR7 1 ;;
    MULT.RC.VV LR6 R0 0 LR5 {{ cr.dotwidth }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.dotwidth }}.L ; INC LR7 1 ; INC LR1 1{% if refill %} ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR5{% endif %}{% if loop %} ; DEC LR8 1 ; BNE LR8 CR1 {{ loop }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.groups }} ; SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR6 64 ;;
batch64:
    LD.MULT R0 LR0 {{ cr.in0 }} ; SET LR4 {{ cr.ntiles }} ;;
tile64:
    LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR5 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    DEC LR7 1 ; BEQ LR4 CR1 tail64 ; INC LR8 63 ;;
pair64:
    {{ pair64(true, 'pair64') }}
    {{ pair64(false) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; DEC LR4 1 ;;
    INC LR2 1 ; B tile64 ;;
tail64:
{% set pairs = ((n - 1) % 128 + 2) // 2 %}
{% if pairs > 1 %}
    SET LR8 CR0 ;;
    INC LR8 {{ pairs - 1 }} ;;
pair_tail64:
    {{ pair64(true, 'pair_tail64') }}
{% endif %}
    {{ pair64(false) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR0 1 ; DEC LR3 1 ; BNE LR3 CR1 batch64 ;;
    HALT ;;
{% elif m == 1 and k % 4 == 0 and n <= 128 %}
{% macro mac(lane, first) %}
    MULT.RC.VE LR13 {{ lane }} 0 LR13 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR13 ;;
    INC LR8 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.groups }} ; SET LR13 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR10 1 ; INC LR11 2 ; INC LR12 3 ;;
fast_group:
    SET LR9 LR0 ; SET LR8 LR1 ; SET LR7 {{ cr.k }} ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;; INC LR9 1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR13 ;; INC LR8 1 ;;
    {{ mac('LR13', true) }}
    {{ mac('LR10', false) }}
    {{ mac('LR11', false) }}
    MULT.RC.VE LR13 LR12 0 LR13 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR7 4 ;;
    BEQ LR7 CR0 fast_store ;;
fast_loop:
    LD.MULT R0 LR9 {{ cr.in0 }} ;; INC LR9 1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR13 ;; INC LR8 1 ;;
    {{ mac('LR13', false) }}
    {{ mac('LR10', false) }}
    {{ mac('LR11', false) }}
    MULT.RC.VE LR13 LR12 0 LR13 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR7 4 ;;
    BNE LR7 CR0 fast_loop ;;
fast_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    ADD LR0 LR0 {{ cr.abatch }} ; ADD LR1 LR1 {{ cr.bbatch }} ; DEC LR3 1 ; BNE LR3 CR1 fast_group ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.groups }} ;;
group:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.m }} ;;
row:
    SET LR7 {{ cr.ntiles }} ; SET LR8 LR1 ;;
tile:
    ADD LR14 LR0 LR4 ; SET LR10 LR5 ;;
    SET LR9 LR14 ; SET LR11 {{ cr.k }} ; SET LR12 CR0 ;;
    SET LR13 CR0 ; INC LR12 4 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR13 ;;
    MULT.RC.VE LR13 LR10 0 LR13 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    DEC LR11 1 ; BEQ LR11 CR0 store ;;
next_k:
    ADD LR8 LR8 {{ cr.ntiles }} ; ADD LR10 LR10 {{ cr.m }} ; DEC LR12 1 ;;
    BNE LR12 CR0 wrap_lane ;;
    SET LR12 CR0 ; ADD LR14 LR14 {{ lr.astep }} ; SET LR10 LR5 ;;
    INC LR12 4 ;;
    SET LR9 LR14 ; B lane_ok ;;
wrap_lane:
    BLT.S LR10 {{ cr.lanes }} lane_ok ;;
    DEC LR10 128 ; INC LR9 1 ; B wrap_lane ;;
lane_ok:
    LD.MULT R0 LR9 {{ cr.in0 }} ;; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR13 ;;
    MULT.RC.VE LR13 LR10 0 LR13 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR11 1 ; BNE LR11 CR1 next_k ;;
store:
    BEQ LR7 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B stored ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
stored:
    INC LR2 1 ; DEC LR7 1 ;;
    SET LR8 {{ cr.ntiles }} ;;
    SUB LR8 LR8 LR7 ;;
    ADD LR8 LR1 LR8 ; BNE LR7 CR0 tile ;;
    INC LR5 1 ; BLT.S LR5 {{ cr.lanes }} m_ok ;;
    SET LR5 CR0 ; INC LR4 1 ;;
m_ok:
    DEC LR6 1 ; BNE LR6 CR1 row ;;
    ADD LR0 LR0 {{ cr.abatch }} ; ADD LR1 LR1 {{ cr.bbatch }} ; DEC LR3 1 ; BNE LR3 CR1 group ;;
    HALT ;;
{% endif %}
