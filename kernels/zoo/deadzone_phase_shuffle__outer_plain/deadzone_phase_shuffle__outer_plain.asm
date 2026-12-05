{# Each reshape takes both horizontal phases from the loaded input site. #}
{% macro gather(name, initial) %}
    SET LR8 CR0 ; SET LR3 {{ initial }} ; INC LR13 1 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    BLT.S {{ lr.width }} CR0 drain_{{ name }} ;;
gather_{{ name }}:
{{ site('LD.MULT R0 LR5 ' ~ cr.in0, 'BLT.S LR8 ' ~ lr.width ~ ' gather_' ~ name) }}
drain_{{ name }}:
{{ site('', '') }}
{% endmacro %}
{% macro site(load, branch) %}
    MULT.VE LR4 CR1 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD14 LRD2 6 ; ADDB LRD2 {{ cr.rewind }} ; SUB LR15 LR15 {{ lr.src_step }} ; ADD LR5 LR5 {{ lr.chunks }} ;;
    MULT.VE LR4 CR1 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD14 LRD2 6 ; ADDB LRD2 {{ cr.fine_width }} ; ADD LR15 LR15 {{ lr.src_step }} ; INC LR8 1 {% if load %} ; {{ load }} ; {{ branch }} {% endif %} ;;
{% endmacro %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; LD.LUT 0 {{ cr.lut_exp2 }} LR7 ;;
{% for i in range(1,5) %}
    INC LR7 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR7 ;;
{% endfor %}
    MULT.VE LR4 CR0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR7 CR1 ;;
    INC LR7 2 ; ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR7 ;;
batch:
    SET LR14 CR0 ; SET LR2 CR0 ;;
first_channel:
    SET LR15 {{ cr.initial_src }} ;;
channel:
    SET LR13 CR0 ;;
row:
    MULT.VE LR4 CR0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{{ gather('a', cr.fine_width) }}
    BGE.S LR13 {{ lr.height }} gate ;;
{{ gather('b', cr.rewind) }}
gate:
    SET LR7 CR0 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.temp }} ;;
    MULT.VE LR4 {{ cr.gain_nx }} 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.VE LR4 {{ cr.gain_nx }} 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; SET LR7 CR1 ;;
    INC LR7 2 ;;
    LD.MULT R0 LR7 {{ cr.temp }} ;;
    MULT.VE LR4 {{ cr.threshold_nx }} 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; SET LR7 CR1 ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.temp }} ;;
    MULT.VE LR4 {{ cr.sixth_nx }} 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.temp }} ;;
    SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR7 {{ cr.temp }} LR4 ;;
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; BLT.S LR13 {{ lr.height }} row ;;
    INC LR14 1 ;;
    BEQ LR14 {{ lr.channels_count }} end_batch ;;
    SUB LR5 LR5 {{ cr.stride }} ; ADD LR15 LR15 {{ lr.src_step }} ;;
    ADD LR15 LR15 {{ lr.src_step }} ;;
    BGE.S LR15 CR0 channel ;;
    INC LR5 1 ; BEQ CR0 CR0 first_channel ;;
end_batch:
    SUB LR5 LR5 {{ lr.chunks }} ; DEC LR0 1 ;;
    INC LR5 1 ;;
    BLT.S CR0 LR0 batch ;;
    HALT ;;
