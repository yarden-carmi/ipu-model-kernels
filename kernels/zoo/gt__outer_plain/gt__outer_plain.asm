{% set full = cr.mask ~ '.L' %}
{% set one = cr.mask ~ '.H' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE relu {{ full }} {{ cr.qf_in0 }}.L {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE relu6 {{ full }} {{ cr.qf_in0 }}.L {{ cr.gate }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.gate }} ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
batch:
    SET LR2 LR9 ;;
{% for group in range((in0_d1 + 127) // 128) %}
{% set g = group %}
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR12 CR0 ;;
    INC LR12 {{ [128, in0_d1 - group * 128] | min }} ;;
channel_{{ group }}:
    SET LR4 LR2 ;;
{% for chunk in range((in0_d2 + 127) // 128) %}
    SET LR6 LR4 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR8 {{ [128, in0_d2 - chunk * 128] | min - 1 }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
gather_{{ g }}_{{ chunk }}:
    BEQ LR7 LR8 gather_last_{{ g }}_{{ chunk }} ;;
    MULT.EE LR5 {{ cr.gain }} 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ one }} ; ADD LR6 LR6 {{ cr.chunks }} ;;
    INC LR7 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; BEQ CR0 CR0 gather_{{ g }}_{{ chunk }} ;;
gather_last_{{ g }}_{{ chunk }}:
    MULT.EE LR5 {{ cr.gain }} 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ one }} ;;
    ACTIVATE.QUANTIZE relu6 {{ full }} {{ cr.qf_in0 }}.L {{ cr.gate }} LR0 ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    ACTIVATE.QUANTIZE relu {{ full }} {{ cr.qf_in0 }}.L {{ cr.gate }} LR0 ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if loop.last %}{{ cr.tail }}.L{% else %}{{ full }}{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR4 LR6 ;;
    ADD LR4 LR4 {{ cr.chunks }} ;;
{% endfor %}
    INC LR3 1 ; INC LR5 1 ;;
    BLT.S LR3 LR12 channel_{{ group }} ;;
    INC LR2 1 ;;
{% endfor %}
    ADD LR9 LR9 {{ cr.plane }} ; INC LR10 1 ; SET LR12 CR0 ;;
    INC LR12 {{ in0_d0 }} ;;
    BLT.S LR10 LR12 batch ;;
    HALT ;;
