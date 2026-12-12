{% set chunks = (out0_d1 + 127) // 128 %}
{% macro bound(ds) %}
    MULT.EE LR6 {{ cr.down }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST
{% endmacro %}
{% macro emit(ds, fetch, branch='', seeded=false) %}
    # Clamp the scaled product before restoring its exponent. The wide scratch
    # format preserves the first bound even when the other sign is much larger.
{% if not seeded %}
    {{ bound(ds) }} ;;
{% endif %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.tail_qf }}.H {{ cr.recip }} LR7{% if fetch %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1{% endif %} ;;
    LD.MULT.CYCLIC LR7 {{ cr.recip }} LR6 ;;
    MULT.EE LR6 {{ cr.cap_down }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.RC.VE LR6 {{ cr.neg_cap }} 0 LR0 {{ ds }}.L {{ cr.tail_qf }}.H ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.recip }} LR7 ;;
    LD.MULT.CYCLIC LR7 {{ cr.recip }} LR6 ;;
    MULT.RC.VE LR6 {{ cr.up }} 0 LR0 {{ ds }}.L {{ cr.qf_out0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1{{ branch }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR1 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ; SET LR4 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR3 ; INC LR3 1 ;;
{% endfor %}
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; INC LR6 128 ; INC LR7 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in1 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.recip }} LR7 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; LD.MULT R1 LR7 {{ cr.recip }} ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
    MULT.VE LR0 {{ cr.down }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.recip }} LR0{% if out0_d0 == 1 %} ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0{% else %} ; DEC LR2 1{% endif %} ;;
{% set seed = out0_d0 == 1 and chunks - 1 <= 32 %}
    LD.MULT R0 LR0 {{ cr.recip }}{% if seed %} ; {{ bound(cr.ds_pair if chunks > 1 else cr.tail_qf) }}{% endif %} ;;
{% if out0_d0 > 1 %}
row:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
{% endif %}
{% if chunks - 1 > 32 %}
    SET LR5 CR0 ;;
chunk:
    {{ emit(cr.ds_pair, true, ' ; INC LR5 1 ; BLT.S LR5 ' ~ cr.full_end ~ ' chunk') }}
{% else %}
{% for i in range(chunks - 1) %}
    {{ emit(cr.ds_pair, true, seeded=seed and loop.first) }}
{% endfor %}
{% endif %}
{% if out0_d0 > 1 %}
    {{ emit(cr.tail_qf, false, ' ; INC LR4 1 ; BLT.S LR4 ' ~ cr.outer_end ~ ' row') }}
{% else %}
    {{ emit(cr.tail_qf, false, ' ; HALT', seeded=seed and chunks == 1) }}
{% endif %}
{% if out0_d0 > 1 %}
    HALT ;;
{% endif %}
