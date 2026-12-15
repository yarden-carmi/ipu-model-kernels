{# Dot products are accumulated into consecutive lanes of the packed output. #}
{% macro product(slot) %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L
{% endmacro %}
{% if out0_d0 == 1 and out0_d1 == 1 and k == 256 and n == 512 and not bias %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
    SET LR7 CR0 ;;
    DEC LR7 1 ;;
    INC LR1 127 ; SET LR8 CR0 ; SET LR9 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    INC LR9 4 ;;
    INC LR0 1 ; LD.MULT R1 LR0 {{ cr.in0 }} ;;
    SET LR0 CR0 ;;
fast_tile:
    SET LR2 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    DEC LR2 1 ;;
fast_feature:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.full }}.L ; INC LR2 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ product('LR0') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BLT.S LR2 LR1 fast_feature ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; INC LR8 1 ;;
    DEC LR4 1 ; BLT.S LR8 LR9 fast_tile ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    INC LR1 128 ; SET LR9 CR0 ; SET LR5 CR0 ;;
    INC LR9 {{ out0_d0 }} ;;
    DEC LR7 1 ; DEC LR5 1 ;;
batch:
    SET LR10 CR0 ; SET LR11 {{ cr.out0_d2 }} ; SET LR14 CR0 ;;
    SET LR2 CR0 ;;
    DEC LR10 1 ; DEC LR14 1 ;;
feature:
    SET LR12 LR5 ; SET LR13 CR0 ; LD.MULT R1 LR14 {{ cr.b }} ; INC LR14 1 ;;
{% for step in range((out0_d1 + 126) // 127) %}
    INC LR13 {{ [127, out0_d1 - step * 127] | min }} ;;
{% endfor %}
position:
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.full }}.L ; SET LR3 LR12 ; SET LR4 LR10 ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
{% for j in range((k + 127) // 128) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ product('LR0') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ product('LR0') }}{% if not loop.last %} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1{% endif %} ;;
{% endfor %}
    SET LR12 LR3 ; INC LR2 1 ; DEC LR13 1 ;;
    BLT.S LR2 LR1 position_check ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; SET LR2 CR0 ;;
position_check:
    BNE LR13 CR0 position ;;
    ADD LR10 LR10 {{ cr.wstep }} ; DEC LR11 1 ; BNE LR11 CR1 feature ;;
    BEQ LR2 CR0 next_batch ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
next_batch:
    SET LR5 LR12 ; DEC LR9 1 ; BNE LR9 CR1 batch ;;
{% endif %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    DEC LR0 1 ; DEC LR1 1 ;;
{% for channel in range(in1_d1) %}
{% for repeat in range(2) %}
    SET LR2 CR0 ; SET LR3 CR0 ;;
{% for step in range(((in1_d2 - 1) // 2 - 1 + 126) // 127) %}
    INC LR3 {{ [127, (in1_d2 - 1) // 2 - 1 - step * 127] | min }} ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.in1 }} ; INC LR0 1 ;;
copy_{{ channel }}_{{ repeat }}:
    MULT.VE LR4 CR1 0 LR4 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{ cr.in1 }} ; INC LR0 1 ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR1 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 LR3 copy_{{ channel }}_{{ repeat }} ;;
    SET LR6 CR0 ;;
    MULT.VE LR4 CR1 0 LR4 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 off on LR6 ; SET LR8 CR0 ;;
    INC LR8 {{ (384 + channel * 64) // 128 }} ; INC LR6 2 ;;
    LD.MULT.CYCLIC LR8 {{ cr.out0 }} LR4 ;;
    SET LR8 CR0 ;;
{% if channel % 2 %}
    INC LR8 64 ;;
{% endif %}
    MULT.RC.VE LR8 CR1 0 LR4 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.STRIDE 64 off on LR6 ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR1 ; INC LR1 1 ;;
{% if repeat == 0 %}
{% for step in range(((in1_d2 + 1) // 2 + 126) // 127) %}
    DEC LR0 {{ [127, (in1_d2 + 1) // 2 - step * 127] | min }} ;;
{% endfor %}
{% endif %}
{% endfor %}
{% endfor %}
    HALT ;;
