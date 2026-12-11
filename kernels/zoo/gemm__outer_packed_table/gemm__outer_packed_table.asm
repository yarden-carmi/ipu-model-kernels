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
{% if in0_d1 <= 128 and k % 2 == 0 %}
    SET LR8 LR6 ; SET LR3 CR0 ; SET LR1 {{ cr.pitch }} ;;
    INC LR8 {{ in0_d1 }} ;;
    SET LR12 CR0 ;;
{% for i in range((k // 2) // 255) %}    INC LR12 255 ;;{% endfor %}
{% if (k // 2) % 255 %}    INC LR12 {{ (k // 2) % 255 }} ;;{% endif %}
    SET LR4 CR0 ;; INC LR4 128 ;; BLT.S LR8 LR4 pair_ready ;;
    DEC LR8 128 ; INC LR3 1 ; DEC LR1 1 ;;
pair_ready:
    SET LR4 LR14 ;; LD.MULT R0 LR4 {{ cr.in0 }} ;;
pair_dot:
    MULT.RC.VE LR0 LR6 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ; ADD LR4 LR4 LR3 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ; ADD LR4 LR4 LR1 ; DEC LR12 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S CR0 LR12 pair_dot ;;
{% else %}
    SET LR3 CR0 ;;
dot:
    MULT.RC.VE LR0 LR6 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ; DEC LR12 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    BEQ LR3 CR0 packed_even ;;
    SET LR3 CR0 ;;
{% if in0_d1 % 128 %}    DEC LR6 {{ in0_d1 % 128 }} ;;
    BLT.S LR6 CR0 packed_odd_carry ;;
{% endif %}
    INC LR4 {{ (2 * in0_d1 + 127) // 128 - in0_d1 // 128 }} ;; B packed_next ;;
{% if in0_d1 % 128 %}
packed_odd_carry:
    INC LR6 128 ;; INC LR4 {{ (2 * in0_d1 + 127) // 128 - in0_d1 // 128 - 1 }} ;; B packed_next ;;
{% endif %}
packed_even:
    INC LR3 1 ;;
{% if in0_d1 % 128 %}    INC LR6 {{ in0_d1 % 128 }} ;;
    SET LR8 CR0 ;; INC LR8 128 ;; BLT.S LR6 LR8 packed_even_nocarry ;;
    DEC LR6 128 ;; INC LR4 {{ in0_d1 // 128 + 1 }} ;; B packed_next ;;
packed_even_nocarry:
    SET LR4 LR4 ;;
{% endif %}
{% if in0_d1 // 128 %}    INC LR4 {{ in0_d1 // 128 }} ;;
{% endif %}
packed_next:
    LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S CR0 LR12 dot ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ;;
{% if k % 2 == 0 %}
{% if in0_d1 % 128 %}    DEC LR6 {{ in0_d1 % 128 }} ;; BLT.S LR6 CR0 restore_lane ;; B lane_restored ;;
restore_lane:
    INC LR6 128 ;;
lane_restored:
{% endif %}
{% endif %}
{% endif %}
{% else %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ;;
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
    INC LR10 1 ; INC LR6 1 ; DEC LR2 1 ;;
    BEQ LR2 CR0 next_batch ;;
    SET LR8 CR0 ;; INC LR8 128 ;;
    BLT.S LR6 LR8 advance_done ;;
    SET LR6 CR0 ; INC LR14 1 ;; B advance_done ;;
next_batch:
    SET LR6 CR0 ;;
{% set batch_step = ((k + 1) // 2) * ((2 * in0_d1 + 127) // 128) - (in0_d1 - 1) // 128 %}
{% for i in range(batch_step // 255) %}    INC LR14 255 ;;{% endfor %}
{% if batch_step % 255 %}    INC LR14 {{ batch_step % 255 }} ;;{% endif %}
{% for i in range(in0_d1 // 255) %}    INC LR2 255 ;;{% endfor %}
{% if in0_d1 % 255 %}    INC LR2 {{ in0_d1 % 255 }} ;;{% endif %}
advance_done:
    DEC LR9 1 ;;
    BLT.S CR0 LR9 batch ;;
    HALT ;;
