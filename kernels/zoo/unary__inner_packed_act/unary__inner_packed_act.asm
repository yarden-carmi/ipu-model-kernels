{% set W = in0_d3 %}
{% set H = in0_d2 %}
{% set kk = [8, 128 // W] | min %}
{% set mm = 8 - kk %}
{% set Rseg = 1 if W == 8 else W // 16 %}
{% set nchunks = (H + 127) // 128 %}
{% macro mult(rc='LR0') %}MULT.RC.VE {{ rc }} CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 {{ mm }}{% endmacro %}
{% macro chunk(hoc, S, dsname) %}
    SET LR8 {{ cr.dst_lo }} ; SET LR9 {{ cr.dst_hi }} ; SET LR5 CR0 ;;
{% if W == 8 %}    SET LR10 CR0 ;;
{% endif %}{% if hoc > 0 %}    INC LR2 1 ;;
{% endif %}{% if W != 8 and S > 32 %}    SET LR11 CR0 ;;
    INC LR11 {{ S - 1 }} ;;
{% endif %}    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% if W == 8 %}
{% for s in range(S) %}
{% if s < S - 1 %}    {{ mult('LR10') }} ;;
    ADDBI LRD8 {{ kk }} ; {% if s % 2 == 0 %}INC LR10 64{% else %}DEC LR10 64 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
{% else %}    {{ mult('LR10') }} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ dsname }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endif %}{% endfor %}
{% elif S <= 32 %}
{% for s in range(S) %}
{% if s < S - 1 %}    {{ mult() }} ;;
    ADDBI LRD8 {{ kk }} ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% else %}    {{ mult() }} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ dsname }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endif %}{% endfor %}
{% else %}
segloop_{{ hoc }}:
    {{ mult() }} ; INC LR5 1 ; BLT.S LR5 LR11 load_{{ hoc }} ;;
    B finseg_{{ hoc }} ;;
load_{{ hoc }}:
    ADDBI LRD8 {{ kk }} ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; B segloop_{{ hoc }} ;;
finseg_{{ hoc }}:
    ADDBI LRD8 {{ kk }} ;;
    {{ mult() }} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ dsname }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endif %}
{% endmacro %}
{% macro body() %}
    SET LR6 {{ cr.src_lo }} ; SET LR7 {{ cr.src_hi }} ; SET LR4 CR0 ;;
wloop:
    SET LR2 LR3 ;;
{% for hoc in range(nchunks) %}
{% set hc = [128, H - hoc * 128] | min %}
{% set S = (hc // 8) * Rseg %}
{{ chunk(hoc, S, cr.active if hc == 128 else cr.tail) }}
{% endfor %}    ADDBI LRD6 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.w_limit }} wloop ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR14 CR0 ; DEC LR1 1 ;;
{% if in0_d0 > 1 %}    SET LR15 CR0 ;;
    SET LR13 CR0 ; INC LR13 {{ in0_d0 - 1 }} ;;
cloop:
    SET LR15 CR0 ;;
nloop:
{{ body() }}
    ADD LR3 LR3 {{ cr.step_n }} ; INC LR15 1 ; BLT.S LR15 LR13 nloop ;;
    ADD LR3 LR3 {{ cr.reset_c }} ; INC LR14 1 ; BLT.S LR14 {{ cr.c_limit }} cloop ;;
{% else %}
plane_loop:
{{ body() }}
    ADD LR3 LR3 {{ cr.reset_c }} ; INC LR14 1 ; BLT.S LR14 {{ cr.c_limit }} plane_loop ;;
{% endif %}
    HALT ;;
