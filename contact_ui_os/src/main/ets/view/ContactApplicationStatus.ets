import { V2NIMFriendAddApplicationStatus, V2NIMTeamJoinActionStatus } from '@nimsdk/base'

export function friendApplicationStatus(status: V2NIMFriendAddApplicationStatus): Resource {
  switch (status) {
    case V2NIMFriendAddApplicationStatus.V2NIM_FRIEND_ADD_APPLICATION_STATUS_INIT: return $r('app.string.os_pending')
    case V2NIMFriendAddApplicationStatus.V2NIM_FRIEND_ADD_APPLICATION_STATUS_AGREED: return $r('app.string.os_accepted')
    case V2NIMFriendAddApplicationStatus.V2NIM_FRIEND_ADD_APPLICATION_STATUS_REJECTED: return $r('app.string.os_declined')
    case V2NIMFriendAddApplicationStatus.V2NIM_FRIEND_ADD_APPLICATION_STATUS_EXPIRED: return $r('app.string.os_expired')
    case V2NIMFriendAddApplicationStatus.V2NIM_FRIEND_ADD_APPLICATION_STATUS_DIRECT_ADD: return $r('app.string.os_added')
    default: return $r('app.string.os_processed')
  }
}

export function teamApplicationStatus(status: V2NIMTeamJoinActionStatus): Resource {
  switch (status) {
    case V2NIMTeamJoinActionStatus.V2NIM_TEAM_JOIN_ACTION_STATUS_INIT: return $r('app.string.os_pending')
    case V2NIMTeamJoinActionStatus.V2NIM_TEAM_JOIN_ACTION_STATUS_AGREED: return $r('app.string.os_accepted')
    case V2NIMTeamJoinActionStatus.V2NIM_TEAM_JOIN_ACTION_STATUS_REJECTED: return $r('app.string.os_declined')
    case V2NIMTeamJoinActionStatus.V2NIM_TEAM_JOIN_ACTION_STATUS_EXPIRED: return $r('app.string.os_expired')
    default: return $r('app.string.os_processed')
  }
}
