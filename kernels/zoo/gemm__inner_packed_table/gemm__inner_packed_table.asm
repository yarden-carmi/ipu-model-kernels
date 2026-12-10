    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;; DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR11 CR0 ;;
    SET LR14 CR0 ;;
{% set average = (act_out0 == 'hardswish' and in0_d2 % 4 != 0 and m > 1) or act_out0 == 'hardsigmoid' %}
{% if average %}
    SET LR1 CR0 ;; INC LR1 11 ; LD.MULT R0 LR1 {{ cr.neg }} ;;
    INC LR1 21 ; MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
{% endif %}
batch:
    SET LR12 {{ cr.channel_config }}.L ;;
channel:
    SET LR5 CR0 ;;
row:
    SET LR1 CR0 ;; INC LR1 13 ;; LD.MULT.CYCLIC LR1 {{ cr.neg }} LR0 ;;
    SET LR1 LR11 ;; LD.MULT R0 LR1 {{ cr.b }} ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.b }} ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.b }} ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ADD LR4 LR2 LR5 ; SET LR6 LR14 ; SET LR7 LR9 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; DEC LR7 1 ;;
tap:
    LD.MULT R0 LR6 {{ cr.w }} ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.w }} ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; ADD LR4 LR4 {{ cr.pitch }} ; LD.MULT R0 LR6 {{ cr.w }} ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; DEC LR7 1 ; BLT.S CR0 LR7 tap ;;
{% if act_out0 == 'hardsigmoid' %}
{% if average %}
    SET LR1 CR0 ;; INC LR1 15 ; LD.MULT R0 LR1 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.channel_config }}.H {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.neg }} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.channel_config }}.H ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
{% elif act_out0 == 'hardswish' %}
{% if average %}
    SET LR1 CR0 ; SET LR4 CR0 ;;
    INC LR1 14 ; INC LR4 37 ; LD.MULT R0 LR1 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR4 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
    SET LR1 CR0 ;; INC LR1 14 ; LD.MULT R0 LR1 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
{% endif %}
{% if average %}
    # Average evenly spaced sub-bin samples to retain small activation values.
{% if act_out0 == 'hardswish' %}
    SET LR1 CR0 ;; INC LR1 33 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
{% endif %}
    SET LR1 CR0 ; SET LR6 CR0 ;;
    INC LR1 9 ;;
    LD.MULT R0 LR1 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR6 ;;
{% for i in range(31) %}
    INC LR6 1 ; MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR6 ;;
{% endfor %}
    INC LR1 22 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
{% for i in range(32) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }} {% if not loop.last %}; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 {% endif %} ;;
{% endfor %}
{% if act_out0 == 'hardswish' %}
    # Replace the small central portion with its linear approximation.
{% macro clip(ptr) %}
    LD.MULT R0 {{ ptr }} {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} {{ ptr }} ;;
    LD.MULT R0 {{ ptr }} {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.SUB.FIRST ; LD.MULT R0 LR7 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} {{ ptr }} ;;
{% endmacro %}
    SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR6 34 ; INC LR7 6 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR6 ;;
    INC LR6 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR6 ;;
    {{ clip('LR6') }}
    # Suppress the central correction on the negative saturated branch.
    SET LR4 CR0 ; SET LR7 CR0 ;;
    INC LR4 37 ; INC LR7 7 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.SUB.FIRST ; LD.MULT R0 LR7 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR4 ;;
    {{ clip('LR1') }}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    INC LR1 3 ; INC LR7 5 ;;
    LD.MULT R0 LR7 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
    DEC LR6 1 ;;
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; INC LR6 1 ;;
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.ADD ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.SUB ; LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.ADD ;;
{% endif %}
{% set activation = 'identity' %}
{% else %}
{% set activation = 'generic' %}
{% endif %}
    INC LR5 1 ;;
    BEQ LR5 {{ cr.pitch }} last_row ;;
    ACTIVATE.QUANTIZE {{ activation }} {{ cr.spatial_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B row ;;
last_row:
    ACTIVATE.QUANTIZE {{ activation }} {{ cr.spatial_tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    INC LR8 1 ; DEC LR12 1 ;; BEQ LR12 CR0 next_batch ;;
    SET LR1 CR0 ;; INC LR1 128 ;; BNE LR8 LR1 channel ;;
    SET LR8 CR0 ; INC LR11 3 ;;
    ADD LR14 LR14 {{ cr.weight_span }} ; B channel ;;
next_batch:
    DEC LR15 1 ;; BEQ LR15 CR0 done ;;
    ADD LR2 LR2 LR10 ;;
    SET LR8 CR0 ; SET LR11 CR0 ; SET LR14 CR0 ;; B batch ;;
done:
    HALT ;;
