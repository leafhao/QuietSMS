"""Rebuild the bundled Chinese binary SMS classifier. Synthetic and disjoint public training pools."""

import json, random, re, unicodedata, itertools
from pathlib import Path
from collections import Counter
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import confusion_matrix, roc_auc_score

ROOT = Path(__file__).resolve().parents[1]
rng = random.Random(309)


def clean(s):
    s = unicodedata.normalize("NFKC", s).lower()
    return re.sub(
        r"[0-9]+",
        "#",
        "".join(c for c in s if "\u4e00" <= c <= "\u9fff" or "a" <= c <= "z" or "0" <= c <= "9"),
    )


# Within each family, compose prefix, core and closing independently.
# Holdout has separate copy and brands; no normalized duplicates are permitted.
positive = [
    (
        "尊贵会员|亲爱的老朋友|回馈新老顾客|尊享礼遇|年度庆典|周年店庆|店铺上新|开业酬宾|年中盛典|您有专属好礼|双十一狂欢|年终大促|换季特惠|新客首单|会员狂欢节",
        "下单立减30元|优惠券即将失效|满200减50|全场低至3折|专享优惠等您来拿|赠送无门槛券|免费试用会员|超值礼包待领取|新人礼金已到账|领红包享折扣|人气好物限时秒杀|全场买一送一|积分兑换大礼包|优惠券包已发放|领券后再减20|限量发售买二赠一|返场特卖抄底价|现金红包待领取|优惠资格为您保留|大额补贴即将过期",
        "立即抢购|立即下单|进店查看|速来选购|速领|先到先得|限今天有效|活动详询门店|最后两小时|点此领取|点击链接领取|现在参与|点击购买|回复1抢购|今日截止|数量有限|戳我领取|错过不再有",
    ),
    (
        "尊敬的客户|资金周转有压力吗|现金周转|好消息|您已通过初审|额度审批通过|您的信用良好|专属通道开启|为您预留|仅限本人办理|老客户回馈|临时周转|凭身份证即可办理",
        "借款额度已批|高额贷款无抵押|备用金50000元待激活|预授信额度80000元|现金贷秒批|提额通道已开启|您的可借额度提升|贷款低息免担保|日息低至1元|限时免息借款|信用贷快速到账|当日放款无需担保|大额分期免息|贷款额度待领取|可贷200000元|授信额度马上过期|资金秒到账|无抵押贷款随借随还|金融周转金待领取",
        "立即申请|快速申请|点此激活|点击链接领取|无需面签|回复Y办理|回复数字1|仅剩3个名额|联系经理咨询|有效期仅剩1天|加微信详谈|点击查看额度|申请通道即将关闭|马上提现|点此支取|立即开通",
    ),
    (
        "福利通知|招聘启事|兼职招募|同城服务|新盘热销|暑期特训|课程招募|诚邀您参加|抽奖结果|内部渠道|特别邀请|幸运用户|恭喜您中奖|系统抽中您|加群领福利",
        "免费领取礼品|邀请好友得奖励|免费体验课|刷单日结|在家兼职高薪日结|日赚500元|高薪诚聘|免费领取资料|投资稳赚不赔|低价好房特价出售|购房补贴限时发放|限量特价房源|领取万元大奖|加好友领取红包|免费试听名额|官方福利群开放|明星导师带单|免费领流量|升级套餐享优惠|领取专属福利",
        "回复数字报名|详情请咨询|加群了解|加微信详谈|速来报名|免费报名|欢迎来电咨询|有意者联系|名额有限|速戳链接|请扫码参与|机会难得|点击链接领取|错过将作废|立即兑换",
    ),
]
negative = [
    (
        "安全提醒|登录确认|身份验证|账号中心|正在注册|您正在修改密码|您正在登录|支付确认|找回密码|设备验证|订单确认|验证身份",
        "验证码123456|动态口令是8794|一次性密码为109280|短信校验码2356|动态密码998821|安全码12345|验证码为300912|PIN码2390|code 234056|动态码530909",
        "5分钟内有效|请勿透露给他人|请妥善保管|如非本人操作请忽略|工作人员不会向您索要|请勿转发|切勿泄露|请确认本人操作|用于登录|已过期",
    ),
    (
        "交易提醒|账户变动|尊敬的客户|尾号1234的银行卡|您的储蓄卡|您的信用卡|您的贷款|还款通知|服务通知|银行提醒|账单通知|账户通知|分期还款提醒",
        "已扣款300元|明日到期请及时还款|本期应还2300元|资金已冻结|已还款成功|还款日期为6月2日|本月账单已出|收入人民币900元|支付成功|您的可用额度已变更|已成功冻结银行卡|消费100元|账单日已更新|还款失败|提前还款申请已受理|贷款已结清|已完成转账|退款已到账|积分已入账|交易失败|刷卡消费80元|银行卡已挂失|您的借款申请已撤销|余额不足",
        "请保持余额充足|如有疑问请联系银行|请核对账单|请留意账户变动|活期余额180元|请知悉|请及时处理|请勿向他人转账|如非本人操作请联系官方客服|详情请查询手机银行",
    ),
    (
        "您的订单|物流提醒|您购买的商品|包裹通知|您的外卖|订单号123|尊敬的顾客|售后通知|出票成功|寄件提醒|订单状态更新|服务通知",
        "已发货|正在派送|已送达|已签收|已放至驿站|已入库|配送完成|取件码2-8-901|自提码3672|已退款|退款申请已通过|已成功支付|已取消|正在运输|快递已放入快递柜|已收到退货|订单已确认|已使用优惠券抵扣|已享受新人立减优惠|您已成功下单|已提交退订申请",
        "请及时取件|感谢购买|预计明日送达|请留意来电|请查看订单详情|祝您生活愉快|请核对收货地址|如有问题请联系配送员|请凭取件码领取|请留意物流信息",
    ),
    (
        "通知|温馨提醒|服务提醒|公司通知|学校通知|出行提示|天气提醒|医院通知|运营商提醒|安全提示|紧急通知|市民服务|预约提醒|业务办理结果",
        "业务已办理成功|退订成功|您的套餐即将到期|流量剩余1GB|余额不足10元|请及时缴费|今日停水|明日停电|暴雨黄色预警|明日降温|您的预约已成功|挂号成功|检查报告可查询|航班延误|列车晚点|您购买的车票已出票|请按时参会|请警惕刷单兼职诈骗|谨防低息贷款诈骗|切勿点击陌生链接|不要轻信中奖短信|谨防冒充客服诈骗|接送时间有变化|号码即将停机|车辆年检即将到期",
        "请提前安排|请留意后续通知|如已办理请忽略|注意安全|出行注意防范|详情请查收|请准时到场|有疑问请咨询工作人员|请关注时间变化|请做好准备",
    ),
    (
        "今天|明天|下午|周末|一会儿|待会儿|刚才|下班后|到家后|晚上|中午|有空的话",
        "去吃饭吗|一起去买东西|开个会吧|快递我帮你拿了|记得还款|记得带上资料|我到门口了|已经到家了|给你发过了|顺路接你|见个面|我在楼下|把发票发给我|我给你转账了|帮我取个件|去店里看看|聊下合同|给你打电话|你几点到|去医院复查",
        "回我一下|别着急|谢谢你|我等你|注意安全|记得回复|收到请回|早点休息|看到回电话|路上小心",
    ),
]
extra = [
    (
        "给老用户的惊喜|春季宠粉节|为您准备好啦|今日福利专场|新品上市",
        "限时大促领优惠|到店享受五折优惠|购物红包再送30|折扣券现在可领|优惠立减仅剩最后一天|爆款限时优惠买一赠一",
        "前往商城抢购|戳此参与|专属福利请收下|点这里领券|快去看看吧",
    ),
    (
        "恭喜符合条件|您的资质已获批|还在为周转发愁|信用评估结果良好",
        "消费备用金可以提现|借钱低息秒到|免息贷款待激活|信用额度已为您提高|8万元借款额度已审批|高薪兼职招聘",
        "戳此申请|无需抵押立即办理|当天即可申请放款|速联系专员|仅对您开放",
    ),
]
regular = [
    (
        "您的手机尾号6888|个人账户提示|还贷提醒|尊敬的持卡人|客户您好",
        "贷款还款已扣款|信用卡本期欠款100元|已办理账户解冻|登录校验码为5566|支付验证码456781|缴费已完成|退款成功原路退回",
        "注意查收|请注意个人信息安全|无需再次操作|以实际扣款为准|请您关注",
    ),
    (
        "系统消息|行程提醒|友情提醒|社区消息|早上好",
        "快递已送至前台|请凭提货码2331取货|今日有强降雨|请不要参与网络刷单|门诊预约已确认|出行时间调整|服务已退订|请把会议纪要发我|文件在桌上|记得关窗",
        "谢谢配合|请勿迟到|保持手机畅通|留意最新动态|祝一切顺利",
    ),
]


def make(groups, count, label, held=False):
    names = "春庭 青枫 方圆 远帆 东海 蓝桥 益丰".split() if not held else ["晚秋", "港湾"]
    for family in groups:
        choices = list(itertools.product(*(field.split("|") for field in family)))
        for a, b, c in rng.sample(choices, min(count, len(choices))):
            if not held and rng.random() < 0.24:
                a = ""
            if not held and rng.random() < 0.20:
                c = ""
            if label and rng.random() < 0.32:
                c += rng.choice(["退订回T", "拒收请回复R", "回复TD退订", "退订请回N", "拒收回T", "回T退订"])
            s = (rng.choice(names) if rng.random() < 0.65 else "") + a + b + c
            yield clean(s), label


def rows(p, n, pos, neg):
    items = list(p) + list(n)
    rng.shuffle(items)
    seen = set()
    for s, y in items:
        if s in seen or s in pos or s in neg:
            continue
        seen.add(s)
        yield s, y


training = dict(rows(make(positive, 1800, 1), make(negative, 1120, 0), {}, {}))
test = dict(rows(make(extra, 90, 1, True), make(regular, 90, 0, True), training, {}))
# Extra short variants added after the first diagnostic pass. Keep the original holdout unchanged.
promo_variants = [
    (
        "新品尝鲜|限时返场|重磅上新|购物节|春夏上新|清仓大促|全店促销|会员节|店长推荐|暑期优惠|邀请体验|今日上架|粉丝专场|月底狂欢",
        "第2件半价|折扣券等你领|新人抵扣券|购物红包|买满再送|充值返利|现金补贴|组合特价|美食代金券|满减福利|优惠加码|全品类打折|品牌好物|尝鲜价|老友福利",
        "到店即送|售完即止|来看看|等你来抢|下单立享|立即领券|到店抢购|不要错过|最后一天|用券更划算|扫码参与|来逛逛|点击小程序",
    ),
    (
        "邀请办理|面向工薪族|免担保|资格已确认|近期缺钱吗|大额利好|免费测额|信用优选|缺口不用愁|无需征信|高薪招聘|有资金需求吗",
        "优享备用金|急需资金|贷款额度已开放|一键借款|额度提升活动|兼职日结|提额申请|招聘兼职|提现额度|免费提额|信用额度升级|小额借款|无手续费借贷|应急周转",
        "联系专员办理|指尖申请|仅需身份证|专员在线|放款快|在线秒到账|一键到账|加客服领取|急速申请|大额可提现|极速审批|加微了解",
    ),
]
ordinary_variants = [
    (
        "通知|转账回执|账户提醒|付款结果|账务提示|交易通知|积分通知|客户服务|安全中心|短信提示",
        "消费记录已生成|银行贷款还款|交易密码错误|信用卡账单已生成|信用额度调整申请已撤销|支付确认|申请审核未通过|证件需更新|已关闭自动扣费|还款日临近|借款申请处理中|流水电子回单",
        "请妥善保存|无需重复操作|请知晓|请及时核对|请注意账户安全|请查收|业务已完成|如有疑问请联系银行",
    ),
    (
        "已取货|到店消费|收款通知|付款完成|订购成功|就诊提醒|出行提醒|到件通知|线上订单|账单明细",
        "已优惠3元|已使用折扣券|本次抵扣10元|已使用满减优惠|预订已确认|已办理退款|商品配送中|请凭此码入场|付款成功|已开具发票|变更已生效|挂号单已生成",
        "请确认|感谢使用|详情见订单|请提前到场|请保留此信息|出示凭证即可|请按时领取|预计明天送达",
    ),
]
supplement = dict(rows(make(promo_variants, 980, 1), make(ordinary_variants, 870, 0), training, test))
training.update(supplement)
from mix import mix
import os

output = Path(os.environ.get("QUIET_OUTPUT", ROOT))
(output / "Training").mkdir(parents=True, exist_ok=True)
(output / "Assets").mkdir(parents=True, exist_ok=True)
samples = list(mix(clean, training, test))
source_counts = {
    name: dict(Counter(y for x, y, source in samples if source == name))
    for name in ["public", "mudou", "synthetic"]
}
print("Selected", source_counts, flush=True)
training = {x: y for x, y, s in samples}
assert len(training) == len(samples) and not set(training).intersection(test)
if os.environ.get("QUIET_AUDIT_ONLY") == "1":
    from mix import strict_evaluation
    from public_data import BASE

    strict_evaluation(clean, training, BASE)
    raise SystemExit(0)
sample_weights = [{"synthetic": 3.0, "public": 1.0, "mudou": 3.0}[s] for x, y, s in samples]
vec = TfidfVectorizer(
    analyzer="char", ngram_range=(1, 3), binary=True, min_df=12, max_features=24000, lowercase=False
)
X = vec.fit_transform(training.keys())
clf = LogisticRegression(C=7.0, max_iter=300, class_weight="balanced", random_state=71).fit(
    X, list(training.values()), sample_weight=sample_weights
)
names = vec.get_feature_names_out()
model = dict(
    version="0.3.1",
    sources=source_counts,
    intercept=float(clf.intercept_[0]),
    train=len(training),
    weights={
        token: [round(float(idf), 7), round(float(w), 7)]
        for token, idf, w in zip(names, vec.idf_, clf.coef_[0])
    },
)
prob = clf.predict_proba(vec.transform(test.keys()))[:, 1]
metrics = dict(
    sources=source_counts,
    train=Counter(training.values()),
    test=Counter(test.values()),
    features=len(names),
    thresholds={
        str(th): confusion_matrix(list(test.values()), prob >= th).tolist() for th in [0.75, 0.85, 0.95]
    },
    auc=round(roc_auc_score(list(test.values()), prob), 4),
)


def save(path, obj):
    (output / path).write_text(
        json.dumps(obj, ensure_ascii=False, separators=(",", ":"), sort_keys=True) + "\n"
    )


save("Assets/Classifier.json", model)
save("Training/metrics.json", metrics)
save(
    "Training/holdout.json",
    [dict(text=t.replace("#", "1234"), label=y, score=float(s)) for (t, y), s in zip(test.items(), prob)],
)
print(metrics)
