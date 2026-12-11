{% set iq = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set chunks = (k + 127) // 128 %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR14 CR0 ;;
    SET LR6 CR0 ; SET LR2 CR0 ;;
{% for i in range(in0_d1 // 255) %}    INC LR2 255 ;;{% endfor %}
{% if in0_d1 % 255 %}    INC LR2 {{ in0_d1 % 255 }} ;;{% endif %}
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR9 {{ cr.batches }} ;;
{% if act_out0 != 'sigmoid' and n >= 96 %}
    SET LR4 LR13 ;;
    INC LR4 3 ;;
    LD.MULT R0 LR4 {{ cr.b }} ;;
    SET LR1 CR0 ;;
    INC LR1 16 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
{% endif %}
batch:
    SET LR7 CR0 ; SET LR11 CR0 ; SET LR15 {{ cr.channel_ds }} ;;
channel:
    LD.MULT R0 LR7 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
    SET LR4 LR14 ; SET LR5 LR11 ; SET LR12 CR0 ;;
{% for i in range((k - 1) // 255) %}    INC LR12 255 ;;{% endfor %}
{% if (k - 1) % 255 %}    INC LR12 {{ (k - 1) % 255 }} ;;{% endif %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
{% if k > 1 %}
{% if false %}
    SET LR8 CR0 ; SET LR12 CR0 ;; INC LR8 125 ; INC LR12 {{ chunks }} ;;
dot_chunk:
    SET LR3 CR0 ;; DEC LR3 1 ;;
dot_fast:
    MULT.RC.VE LR0 LR3 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ; INC LR3 1 ; BLT.S LR3 LR8 dot_fast ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; DEC LR12 1 ; INC LR4 1 ; INC LR3 1 ;;
    BEQ LR12 CR0 dot_done ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ; B dot_chunk ;;
dot_done:
    INC LR5 1 ;;
{% else %}
    SET LR3 LR6 ; SET LR8 CR0 ;; INC LR8 128 ;;
{% set step = ((in0_d1 + 63) // 64) * ((in0_d0 * 64 + 127) // 128) %}
{% if step <= 255 %}
    ADD LR12 LR12 LR11 ;;
dot:
    MULT.RC.VE LR0 LR3 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ; INC LR4 {{ step }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; BLT.S LR5 LR12 dot ;;
{% else %}
dot:
    MULT.RC.VE LR0 LR3 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ; DEC LR12 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
{% set step = ((in0_d1 + 63) // 64) * ((in0_d0 * 64 + 127) // 128) %}
{% for i in range(step // 255) %}    INC LR4 255 ;;{% endfor %}
{% if step % 255 %}    INC LR4 {{ step % 255 }} ;;{% endif %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    BLT.S CR0 LR12 dot ;;
{% endif %}
{% endif %}
{% endif %}
{% if true %}
    MULT.RC.VE LR0 {{ 'LR3' if k > 1 else 'LR6' }} 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ;;
{% endif %}
    SET LR11 LR5 ;;
{% if act_out0 == 'sigmoid' %}
    SET LR1 CR0 ;;
{% for i in range(5) %}    LD.LUT {{ i }} {{ cr.lut }} LR1 ;; INC LR1 1 ;;{% endfor %}
    SET LR3 CR0 ; SET LR1 CR0 ;;
    INC LR3 1 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.guard }} LR3 ;;
    LD.MULT R0 LR3 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
    INC LR1 2 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.guard }} LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    LD.MULT R0 LR13 {{ cr.b }} ; SET LR4 LR13 ;;
    INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.guard }} LR0 ;;
    SET LR4 LR13 ; LD.MULT R0 LR3 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB.FIRST ; LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.guard }} LR3 ;;
    LD.MULT R0 LR3 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.guard }} LR1 ;;
    SET LR4 LR13 ; SET LR8 CR0 ;;
    INC LR4 9 ; INC LR8 128 ; LD.MULT.CYCLIC LR4 {{ cr.b }} LR0 ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.b }} LR8 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB.FIRST ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
    SET LR1 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR1 ;; INC LR1 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE exp2 {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.guard }} LR3 ;;
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.guard }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
{% else %}
{% if n >= 96 %}
    SET LR1 CR0 ;;
    INC LR1 17 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR1 ;;
{% endif %}
    LD.MULT R0 LR13 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
{% if n >= 96 %}
    SET LR4 LR13 ;;
    INC LR4 1 ;;
    LD.MULT R0 LR4 {{ cr.b }} ;;
    SET LR1 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.b }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
{% for i in range(7) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
{% endfor %}
    SET LR1 CR0 ;;
    INC LR1 16 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.guard }} LR0 ;;
{% for i in range(8) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if not loop.last %}; INC LR1 1 {% endif %} ;;
    {% if not loop.last %}LD.MULT.CYCLIC LR1 {{ cr.guard }} LR0 ;;{% endif %}
{% endfor %}
    SET LR1 CR0 ; SET LR4 LR13 ;;
    INC LR1 18 ; INC LR4 6 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
    DEC LR1 1 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.SUB.FIRST ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.SUB.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.guard }} LR0 ;;
    INC LR1 1 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; INC LR4 2 ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.ADD ;;
{% endif %}
{% endif %}
    DEC LR15 1 ;;
    BEQ LR15 CR0 last ;;
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 == 'sigmoid' or n >= 96 else 'generic' }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; INC LR7 1 ; B channel ;;
last:
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 == 'sigmoid' or n >= 96 else 'generic' }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; DEC LR2 1 ;;
    BEQ LR2 CR0 next_batch ;;
{% for i in range(in0_d0 // 255) %}    INC LR6 255 ;;{% endfor %}
{% if in0_d0 % 255 %}    INC LR6 {{ in0_d0 % 255 }} ;;{% endif %}
    SET LR8 CR0 ;;
{% set span = [128, in0_d0 * 64] | min %}
{% for i in range(span // 255) %}    INC LR8 255 ;;{% endfor %}
{% if span % 255 %}    INC LR8 {{ span % 255 }} ;;{% endif %}
    BLT.S LR6 LR8 advance_done ;;
    SUB LR6 LR6 LR8 ;;
{% set group = 1 %}
{% for i in range(group // 255) %}    INC LR14 255 ;;{% endfor %}
{% if group % 255 %}    INC LR14 {{ group % 255 }} ;;{% endif %}
    B advance_done ;;
next_batch:
    SET LR14 CR0 ;;
{% set rewind = (((in0_d1 - 1) % 64) * in0_d0) % 128 %}
{% for i in range(rewind // 255) %}    DEC LR6 255 ;;{% endfor %}
{% if rewind % 255 %}    DEC LR6 {{ rewind % 255 }} ;;{% endif %}
    INC LR6 1 ;;
{% for i in range(in0_d1 // 255) %}    INC LR2 255 ;;{% endfor %}
{% if in0_d1 % 255 %}    INC LR2 {{ in0_d1 % 255 }} ;;{% endif %}
advance_done:
    DEC LR9 1 ;;
    BLT.S CR0 LR9 batch ;;
    HALT ;;
